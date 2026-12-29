import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';


import '../core/look.dart';
import '../core/money.dart';
import '../core/period.dart';
import '../data/finance_repository.dart';
import '../billing/billing.dart';
import '../data/models.dart';
import '../services/bank_sms_parser.dart';
import '../services/metal_prices.dart';
import '../services/recurring_detector.dart';
import '../l10n/l10n.dart';

/// حالة التطبيق المشتركة بين الشاشات.
/// يُرمى عند محاولة إضافة أو تعديل بيانات بدون اشتراك فعّال.
class PremiumRequired implements Exception {
  const PremiumRequired();
}

/// تنبيه يظهر في الرئيسية وبعد تسجيل مصروف.
class AppAlert {
  const AppAlert(this.message, {this.severe = false, this.categoryId, this.accountId});
  final String message;

  /// اتخطى الحد (مش بس قرّب).
  final bool severe;
  final int? categoryId;
  final int? accountId;
}

class AppState extends ChangeNotifier {
  AppState(this.repo, {Billing? billing, MetalPriceService? metalService})
      : billing = billing ?? FreeBilling(),
        _metalService = metalService ?? MetalPriceService() {
    this.billing.addListener(notifyListeners);
  }
  final FinanceRepository repo;
  final Billing billing;
  final MetalPriceService _metalService;

  /// يُستدعى لما مستخدم بدون اشتراك يحاول يضيف أو يعدّل (يفتح شاشة الاشتراك).
  void Function()? onPremiumRequired;

  /// بعد انتهاء التجربة بدون اشتراك: يقدر يشوف ويصدّر بياناته بس، من غير إضافة أو تعديل.
  bool get readOnly => !billing.isPremium;

  /// يرجع true لو مسموح بالتعديل، وإلا يفتح شاشة الاشتراك ويرجع false.
  bool ensurePremium() {
    if (!readOnly) return true;
    onPremiumRequired?.call();
    return false;
  }

  late AppSettings settings;
  late FinancialPeriod period;
  List<Category> categories = [];
  List<Account> accounts = [];
  Map<int, int> balances = {};
  int netWorth = 0;
  List<BudgetStatus> budgets = [];
  PeriodSummary? summary;
  List<TransactionRecord> transactions = [];
  List<Reminder> openReminders = [];

  /// أسعار جرام الذهب والفضة المحفوظة بعملة التطبيق.
  Map<MetalKey, MetalPrice> metalPrices = {};
  final Map<String, DateTime> _metalFetchedAt = {};

  /// عمليات من رسايل البنوك مستنية تأكيد.
  int pendingImports = 0;

  /// نتيجة آخر قراءة للرسايل والإشعارات: عشان لو مفيش عمليات نعرف المشكلة في القراءة ولا في التعرّف.
  ({DateTime at, int read, int recognized, int added})? lastScan;

  /// مصاريف بتتكرر كل شهر ممكن تتحول فواتير.
  List<RecurringSuggestion> recurring = [];
  bool loading = true;

  /// صورة الخلفية. بتتقري مرة عند الفتح ولما تتغير، مش في كل تحديث.
  Uint8List? wallpaper;

  /// آخر 6 شهور (أو أقل) لحد الفترة المختارة، لأعمدة الرئيسية.
  List<MonthTotals> recentMonths = [];

  /// مصروف نفس عدد الأيام من الفترة اللي فاتت. null لو مفيش فترة قبلها أو مفيهاش مصروف.
  int? previousExpense;
  List<BudgetSuggestion> budgetSuggestions = [];

  Future<void> init() async {
    settings = await repo.getSettings();
    period = _currentPeriod(settings.monthStartDay);
    await repo.generateReminders();
    wallpaper = await repo.getWallpaper();
    await refresh();
  }

  Future<void> refresh() async {
    settings = await repo.getSettings();
    appLang = language;
    categories = await repo.getCategories();
    accounts = await repo.getAccounts();
    balances = await repo.accountBalances();
    netWorth = await repo.netWorth();
    metalPrices = await repo.getMetalPrices(settings.currencyCode);
    budgets = await repo.getBudgets(period);
    summary = await repo.getSummary(period);
    transactions = await repo.getTransactions(period);
    openReminders = await repo.getOpenReminders();
    pendingImports = await repo.pendingImportCount();
    recurring = await repo.recurringSuggestions();
    await _loadComparison();
    budgetSuggestions = await repo.budgetSuggestions(period, settings.monthStartDay);
    loading = false;
    notifyListeners();
  }

  Future<void> _loadComparison() async {
    final day = settings.monthStartDay;
    final first = FinancialPeriod.first(day);
    final all = [period];
    while (all.length < 6 && all.first.start.isAfter(first.start)) {
      all.insert(0, all.first.previous(day));
    }
    recentMonths = await repo.monthlyTotals(all);
    previousExpense = null;
    if (all.length < 2) return;
    var prev = all[all.length - 2];
    final now = DateTime.now();
    if (period.contains(now)) {
      // الشهر لسه مخلصش: نقارن بنفس عدد الأيام من الشهر اللي فات.
      final days = DateTime.utc(now.year, now.month, now.day)
          .difference(DateTime.utc(period.start.year, period.start.month, period.start.day))
          .inDays;
      final end = DateTime(prev.start.year, prev.start.month, prev.start.day + days);
      if (end.isBefore(prev.end)) prev = FinancialPeriod(prev.start, end);
    }
    final e = (await repo.monthlyTotals([prev])).first.expense;
    if (e > 0) previousExpense = e;
  }

  Future<void> setLook(Look look) async {
    await repo.updateSettings(look: look);
    await refresh();
  }

  /// يحفظ صورة الخلفية ويختار شكل "صورة".
  Future<void> setWallpaper(Uint8List bytes) async {
    await repo.setWallpaper(bytes);
    wallpaper = bytes;
    await setLook(settings.look.copyWith(shape: LookShape.photo));
  }

  String fmt(int minor, {String? sign}) => Money.format(minor, settings.currencyCode, sign: sign);

  int balanceOf(int accountId) => balances[accountId] ?? 0;
  int get totalBalance => balances.values.fold(0, (a, b) => a + b);

  /// إجمالي المستحق على المستخدم لحسابات الدين: البطاقات وتطبيقات التمويل (رقم موجب). مضمَّن بالسالب في [totalBalance].
  int get totalOwed => accounts
      .where((a) => a.isLiability)
      .map((a) => -balanceOf(a.id))
      .where((v) => v > 0)
      .fold(0, (a, b) => a + b);
  /// المستحق والمتاح من الحد لحساب دين.
  CreditStatus creditOf(Account a) => CreditStatus.of(a, balanceOf(a.id));

  /// حسابات الدين اللي قرّبت (80%) أو عدّت حدها الائتماني.
  List<Account> get creditWarnings => accounts.where((a) {
        final c = creditOf(a);
        return a.isLiability && (c.isNear || c.isOver);
      }).toList();

  /// تنبيهات الشاشة الرئيسية: ميزانيات قرّبت (80%) أو اتخطت، وحسابات دين قرّبت من حدها أو عدّته.
  List<AppAlert> get alerts => [
        for (final b in budgets)
          if (b.isOver)
            AppAlert(tr('تجاوزت ميزانية {0} بـ {1}', [b.name, fmt(-b.remaining)]), severe: true, categoryId: b.categoryId)
          else if (b.isNear)
            AppAlert(tr('استهلكت {0}% من ميزانية {1}، فاضل {2}', [(b.ratio * 100).round(), b.name, fmt(b.remaining)]),
                categoryId: b.categoryId),
        for (final a in creditWarnings) creditAlert(a)!,
      ];

  /// تنبيه حد ائتماني لحساب، أو null لو بعيد عن الحد.
  AppAlert? creditAlert(Account a) {
    final c = creditOf(a);
    if (!a.isLiability) return null;
    if (c.isOver) return AppAlert(tr('{0} عدّى الحد الائتماني بـ {1}', [a.name, fmt(-c.available!)]), severe: true, accountId: a.id);
    if (c.isNear) {
      return AppAlert(tr('{0} استخدمت {1}% من الحد، المتاح {2}', [a.name, (c.ratio * 100).round(), fmt(c.available!)]),
          accountId: a.id);
    }
    return null;
  }

  Account? accountById(int? id) => id == null ? null : accounts.where((a) => a.id == id).firstOrNull;
  Category? categoryById(int? id) => id == null ? null : categories.where((c) => c.id == id).firstOrNull;

  List<Category> categoriesOf(String type) => categories.where((c) => c.type == type).toList();

  List<Reminder> get overdue =>
      openReminders.where((r) => r.statusOn(DateTime.now()) == ReminderStatus.overdue).toList();

  /// الفترة الحالية، بس مش قبل أول فترة في التطبيق (سبتمبر 2026).
  static FinancialPeriod _currentPeriod(int startDay) {
    final now = FinancialPeriod.forDate(DateTime.now(), startDay);
    final first = FinancialPeriod.first(startDay);
    return now.start.isBefore(first.start) ? first : now;
  }

  /// الفترات اللي تظهر في القائمة المنسدلة: من فترة سبتمبر 2026 لحد الفترة الجاية.
  List<FinancialPeriod> get availablePeriods {
    final startDay = settings.monthStartDay;
    var last = _currentPeriod(startDay).next(startDay);
    if (period.start.isAfter(last.start)) last = period;
    return FinancialPeriod.range(startDay, last);
  }

  bool get canGoPrevious => period.start.isAfter(FinancialPeriod.first(settings.monthStartDay).start);
  bool get canGoNext => period != availablePeriods.last;

  Future<void> goToPeriod(FinancialPeriod p) async {
    period = p;
    await refresh();
  }

  Future<void> goToPreviousPeriod() async {
    if (!canGoPrevious) return;
    period = period.previous(settings.monthStartDay);
    await refresh();
  }

  Future<void> goToNextPeriod() async {
    if (!canGoNext) return;
    period = period.next(settings.monthStartDay);
    await refresh();
  }

  Future<void> setMonthStartDay(int day) async {
    await repo.updateSettings(monthStartDay: day);
    period = _currentPeriod(day);
    await refresh();
  }

  Future<void> setAppLock(bool on) async {
    await repo.updateSettings(appLock: on);
    await refresh();
  }

  Future<void> setThemeMode(String mode) async {
    await repo.updateSettings(themeMode: mode);
    await refresh();
  }

  /// لغة الواجهة: 'ar' أو 'en'.
  String get language => settings.language == 'en' ? 'en' : 'ar';

  Future<void> setLanguage(String lang) async {
    await repo.updateSettings(language: lang);
    await refresh();
  }

  Future<void> setCurrency(String code) async {
    await repo.updateSettings(currencyCode: code);
    await refresh();
  }

  /// يقرا رسايل البنوك الجديدة عن طريق [reader] ويحفظ العمليات مستنية التأكيد.
  /// القراءة مش تعديل في بيانات المستخدم فمش محتاجة اشتراك، التأكيد بس هو اللي محتاجه.
  Future<int> importSms(Future<List<RawSms>> Function(DateTime since) reader, {DateTime? now}) async {
    final since = await repo.lastImportedSmsAt() ??
        (now ?? DateTime.now()).subtract(const Duration(days: 45));
    final messages = await reader(since);
    final added = await repo.importSms(messages);
    lastScan = (
      at: now ?? DateTime.now(),
      read: messages.length,
      recognized: messages.where((m) => BankSmsParser.parse(m.sender, m.body) != null).length,
      added: added,
    );
    await refresh();
    return added;
  }

  /// أسعار النت بالجنيه المصري بس. باقي العملات سعر الجرام فيها بيتكتب يدوي.
  bool get hasLiveMetalPrices => settings.currencyCode == MetalPriceService.currency;

  /// يحدّث أسعار الجرام من النت ويعيد حساب السبايك. بيكلم النت بس لو فيه سبايك بالوزن (أو [metals] متحددة)،
  /// ومرة كل ساعة إلا لو [force]. يرجع false لو سعر مطلوب معرفناش نجيبه.
  /// مش تعديل في بيانات المستخدم فمش محتاج اشتراك.
  Future<bool> refreshMetalPrices({Set<String>? metals, bool force = false}) async {
    if (!hasLiveMetalPrices) return true;
    final now = DateTime.now();
    final wanted = (metals ?? {for (final a in await repo.getAssets()) if (a.isWeighed) a.type}).where((m) {
      final last = _metalFetchedAt[m];
      return force || last == null || now.difference(last) >= const Duration(hours: 1);
    }).toList();
    if (wanted.isEmpty) return true;
    final results = await Future.wait(wanted.map(_metalService.fetch));
    final quotes = <MetalQuote>[];
    for (final (i, r) in results.indexed) {
      if (r.isEmpty) continue;
      _metalFetchedAt[wanted[i]] = now;
      quotes.addAll(r);
    }
    if (quotes.isNotEmpty) {
      await repo.saveMetalQuotes(MetalPriceService.currency, quotes);
      await refresh();
    }
    return results.every((r) => r.isNotEmpty);
  }

  /// غلاف عام: ينفّذ عملية على قاعدة البيانات ثم يحدّث الشاشات.
  /// كل إضافة أو تعديل أو حذف يمر من هنا، فهو نقطة التحقق الوحيدة من الاشتراك.
  Future<T> run<T>(Future<T> Function(FinanceRepository r) action) async {
    if (!ensurePremium()) throw const PremiumRequired();
    final result = await action(repo);
    await refresh();
    return result;
  }
}

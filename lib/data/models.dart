import '../core/look.dart';
import '../core/period.dart';

enum TxType { income, expense, transfer, saving }

class AppSettings {
  final String currencyCode;
  final String language;
  final int monthStartDay;
  final String themeMode;
  final int? defaultAccountId;
  final bool onboardingDone;
  final bool appLock;
  final Look look;

  const AppSettings({
    required this.currencyCode,
    required this.language,
    required this.monthStartDay,
    required this.themeMode,
    required this.defaultAccountId,
    required this.onboardingDone,
    this.appLock = false,
    this.look = const Look(),
  });

  factory AppSettings.fromMap(Map<String, Object?> m) => AppSettings(
        currencyCode: m['currency_code'] as String,
        language: m['language'] as String,
        monthStartDay: m['month_start_day'] as int,
        themeMode: m['theme_mode'] as String,
        defaultAccountId: m['default_account_id'] as int?,
        onboardingDone: (m['onboarding_done'] as int) == 1,
        appLock: ((m['app_lock'] as int?) ?? 0) == 1,
        look: Look.fromMap(m),
      );
}

class Account {
  final int id;
  final String name;
  final String type;
  final int openingBalance;
  final String icon;
  final int color;

  /// الحد الائتماني لحسابات الدين (null = غير محدد).
  final int? creditLimit;

  /// آخر 4 أرقام من كروت الحساب، لمطابقة رسايل البنك.
  final List<String> cardLast4;
  const Account(this.id, this.name, this.type, this.openingBalance, this.icon, this.color,
      {this.creditLimit, this.cardLast4 = const []});

  /// "1234, 5678" ← ['1234','5678']: أي 4 أرقام متتالية.
  static List<String> parseLast4(String? raw) =>
      RegExp(r'[0-9]{4}').allMatches(raw ?? '').map((m) => m.group(0)!).toSet().toList();

  /// حساب دين (بطاقة ائتمان أو تطبيق تمويل وتقسيط): رصيده السالب مبلغ مستحق على المستخدم.
  bool get isLiability => isLiabilityType(type);
  static bool isLiabilityType(String type) => type == 'financing' || type == 'card';

  factory Account.fromMap(Map<String, Object?> m) => Account(
        m['id'] as int,
        m['name'] as String,
        m['type'] as String,
        m['opening_balance'] as int,
        m['icon'] as String,
        m['color'] as int,
        creditLimit: m['credit_limit'] as int?,
        cardLast4: parseLast4(m['card_last4'] as String?),
      );
}

/// حالة حساب الدين: المستحق والمتاح من الحد.
class CreditStatus {
  final int owed;
  final int? limit;
  const CreditStatus(this.owed, this.limit);

  factory CreditStatus.of(Account a, int balance) => CreditStatus(balance < 0 ? -balance : 0, a.creditLimit);

  int? get available => limit == null ? null : limit! - owed;
  double get ratio => (limit == null || limit == 0) ? 0 : owed / limit!;
  bool get isOver => limit != null && owed > limit!;
  bool get isNear => limit != null && !isOver && ratio >= 0.8;
}

/// خطة أقساط على حساب دين: كل قسط استحقاق (reminder) لفاتورة مربوطة بالحساب.
class InstallmentPlan {
  final Bill bill;
  final int count;
  final int paidCount;
  final int total;
  final int paidAmount;
  final DateTime? nextDue;
  final int? nextAmount;
  const InstallmentPlan(this.bill, this.count, this.paidCount, this.total, this.paidAmount, this.nextDue, this.nextAmount);

  int get remaining => total - paidAmount;
  bool get isDone => nextDue == null;
}

/// عملية اتقرت من رسالة بنك ومستنية تأكيد المستخدم.
class SmsImport {
  final int id;
  final String sender;
  final String body;
  final DateTime receivedAt;
  final int amount;
  final bool isDebit;
  final String? last4;
  final String? merchant;
  final String? bank;
  final int? accountId;
  final String status;
  const SmsImport({
    required this.id,
    required this.sender,
    required this.body,
    required this.receivedAt,
    required this.amount,
    required this.isDebit,
    this.last4,
    this.merchant,
    this.bank,
    this.accountId,
    required this.status,
  });

  factory SmsImport.fromMap(Map<String, Object?> m) => SmsImport(
        id: m['id'] as int,
        sender: m['sender'] as String,
        body: m['body'] as String,
        receivedAt: DateTime.parse(m['received_at'] as String),
        amount: m['amount'] as int,
        isDebit: m['direction'] == 'debit',
        last4: m['last4'] as String?,
        merchant: m['merchant'] as String?,
        bank: m['bank'] as String?,
        accountId: m['account_id'] as int?,
        status: m['status'] as String,
      );
}

/// اقتراح فئة لعملية من رسالة، من آخر مرة سجّلت فيها نفس المحل.
class ImportSuggestion {
  final int? categoryId;
  final int? itemId;
  const ImportSuggestion(this.categoryId, this.itemId);
}

class Item {
  final int id;
  final int categoryId;
  final String name;
  final String? icon;
  final int? color;
  const Item(this.id, this.categoryId, this.name, {this.icon, this.color});

  factory Item.fromMap(Map<String, Object?> m) => Item(
        m['id'] as int,
        m['category_id'] as int,
        m['name'] as String,
        icon: m['icon'] as String?,
        color: m['color'] as int?,
      );
}

class Category {
  final int id;
  final String name;
  final String type; // income | expense
  final String icon;
  final int color;
  final List<Item> items;
  const Category(this.id, this.name, this.type, this.icon, this.color, this.items);

  bool get isIncome => type == 'income';

  factory Category.fromMap(Map<String, Object?> m, List<Item> items) => Category(
        m['id'] as int,
        m['name'] as String,
        m['type'] as String,
        m['icon'] as String,
        m['color'] as int,
        items,
      );
}

class TransactionRecord {
  final int id;
  final TxType type;
  final int amount;
  final DateTime date;
  final int? accountId;
  final int? toAccountId;
  final int? categoryId;
  final int? itemId;
  final int? billId;
  final int? savingsGoalId;

  /// الذهب أو الفضة اللي الحركة دي تمن شراءه.
  final int? assetId;
  final String? note;
  // حقول مساعدة للعرض (من JOIN)
  final String? categoryName;
  final String? categoryIcon;
  final int? categoryColor;
  final String? itemName;
  final String? itemIcon;
  final int? itemColor;
  final String? accountName;
  final String? toAccountName;

  const TransactionRecord({
    required this.id,
    required this.type,
    required this.amount,
    required this.date,
    this.accountId,
    this.toAccountId,
    this.categoryId,
    this.itemId,
    this.billId,
    this.savingsGoalId,
    this.assetId,
    this.note,
    this.categoryName,
    this.categoryIcon,
    this.categoryColor,
    this.itemName,
    this.itemIcon,
    this.itemColor,
    this.accountName,
    this.toAccountName,
  });

  factory TransactionRecord.fromMap(Map<String, Object?> m) => TransactionRecord(
        id: m['id'] as int,
        type: TxType.values.byName(m['type'] as String),
        amount: m['amount'] as int,
        date: parseDateKey(m['date'] as String),
        accountId: m['account_id'] as int?,
        toAccountId: m['to_account_id'] as int?,
        categoryId: m['category_id'] as int?,
        itemId: m['item_id'] as int?,
        billId: m['bill_id'] as int?,
        savingsGoalId: m['savings_goal_id'] as int?,
        assetId: m['asset_id'] as int?,
        note: m['note'] as String?,
        categoryName: m['category_name'] as String?,
        categoryIcon: m['category_icon'] as String?,
        categoryColor: m['category_color'] as int?,
        itemName: m['item_name'] as String?,
        itemIcon: m['item_icon'] as String?,
        itemColor: m['item_color'] as int?,
        accountName: m['account_name'] as String?,
        toAccountName: m['to_account_name'] as String?,
      );

  /// شراء ذهب أو فضة من رصيد حساب: خارج من الحساب ومن غير حساب مستلم.
  /// بيفضل صحيح لو الأصل نفسه اتمسح ([assetId] بيفضى).
  bool get isAssetPurchase => type == TxType.transfer && accountId != null && toAccountId == null;

  /// أثر الحركة على رصيد حساب معيّن (موجب = زيادة، سالب = نقص).
  int effectOn(int accountId) {
    switch (type) {
      case TxType.income:
        return accountId == this.accountId ? amount : 0;
      case TxType.expense:
      case TxType.saving:
        return accountId == this.accountId ? -amount : 0;
      case TxType.transfer:
        if (accountId == toAccountId) return amount;
        if (accountId == this.accountId) return -amount;
        return 0;
    }
  }
}

class SavingsGoal {
  final int id;
  final String name;
  final int targetAmount;
  final int savedAmount;
  final DateTime? targetDate;
  final bool isCompleted;
  const SavingsGoal(this.id, this.name, this.targetAmount, this.savedAmount, this.targetDate, this.isCompleted);

  double get progress => targetAmount == 0 ? 0 : (savedAmount / targetAmount).clamp(0, 1).toDouble();

  factory SavingsGoal.fromMap(Map<String, Object?> m) => SavingsGoal(
        m['id'] as int,
        m['name'] as String,
        m['target_amount'] as int,
        m['saved_amount'] as int,
        m['target_date'] == null ? null : parseDateKey(m['target_date'] as String),
        (m['is_completed'] as int) == 1,
      );
}

class Asset {
  final int id;
  final String name;
  final String type;
  final int currentValue;
  final int? purchaseValue;
  final String? note;

  /// للذهب والفضة: الوزن بالجرام ×1000، والعيار (أو نقاء الفضة).
  final int? weight;
  final int? purity;

  /// الشركة أو التاجر، وفرق سعره عن السوق للجرام: كاش باك بالموجب، أو أقل من السوق بالسالب.
  final String? dealer;
  final int extraPerGram;

  /// الحساب اللي اتخصم منه سعر الشراء وتاريخ الخصم، أو null لو مفيش خصم.
  final int? paidAccountId;
  final String? paidAccountName;
  final DateTime? paidOn;

  /// للجنيهات الذهب: وزن العملة الواحدة ×1000. null للسبايك.
  final int? coinWeight;
  int? get coinCount => coinWeight == null || weight == null ? null : weight! ~/ coinWeight!;
  const Asset(this.id, this.name, this.type, this.currentValue, this.purchaseValue, this.note,
      {this.weight, this.purity, this.dealer, this.extraPerGram = 0, this.coinWeight, this.paidAccountId, this.paidAccountName, this.paidOn});

  bool get isMetal => type == 'gold' || type == 'silver';

  /// سبيكة ليها وزن وعيار، فقيمتها بتتحسب من سعر الجرام.
  bool get isWeighed => isMetal && weight != null && purity != null;

  /// المكسب (أو الخسارة بالسالب) عن سعر الشراء، أو null لو سعر الشراء مش متسجل.
  int? get gain => purchaseValue == null ? null : currentValue - purchaseValue!;

  factory Asset.fromMap(Map<String, Object?> m) => Asset(
        m['id'] as int,
        m['name'] as String,
        m['type'] as String,
        m['current_value'] as int,
        m['purchase_value'] as int?,
        m['note'] as String?,
        weight: m['weight'] as int?,
        purity: m['purity'] as int?,
        dealer: m['dealer'] as String?,
        extraPerGram: m['extra_per_gram'] as int,
        coinWeight: m['coin_weight'] as int?,
        paidAccountId: m['paid_account_id'] as int?,
        paidAccountName: m['paid_account_name'] as String?,
        paidOn: m['paid_on'] == null ? null : parseDateKey(m['paid_on'] as String),
      );
}

/// معدن وعياره، زي (metal: 'gold', purity: 24).
typedef MetalKey = ({String metal, int purity});

/// سعر جرام اتقرا من النت (المبلغ ×1000).
class MetalQuote {
  final MetalKey key;
  final int price;
  final DateTime asOf;
  const MetalQuote(this.key, this.price, this.asOf);
}

/// سعر الجرام المحفوظ لعيار معين: اللي كتبه المستخدم ليه الأولوية على سعر النت.
class MetalPrice {
  final int? auto;
  final DateTime? asOf;
  final int? manual;
  const MetalPrice({this.auto, this.asOf, this.manual});

  int? get value => manual ?? auto;
  bool get isManual => manual != null;
}

class Bill {
  final int id;
  final String name;
  final int amount;
  final int? categoryId;
  final int? itemId;
  final int? accountId;
  final DateTime firstDueDate;
  final String recurrence;
  final int remindDaysBefore;
  final DateTime? endDate;
  final bool isActive;

  /// لو موجود: الفاتورة خطة أقساط على حساب الدين ده، ودفعها تحويل للحساب مش مصروف.
  final int? debtAccountId;
  const Bill({
    required this.id,
    required this.name,
    required this.amount,
    this.categoryId,
    this.itemId,
    this.accountId,
    required this.firstDueDate,
    required this.recurrence,
    required this.remindDaysBefore,
    this.endDate,
    required this.isActive,
    this.debtAccountId,
  });

  bool get isInstallment => debtAccountId != null;

  factory Bill.fromMap(Map<String, Object?> m) => Bill(
        id: m['id'] as int,
        name: m['name'] as String,
        amount: m['amount'] as int,
        categoryId: m['category_id'] as int?,
        itemId: m['item_id'] as int?,
        accountId: m['account_id'] as int?,
        firstDueDate: parseDateKey(m['first_due_date'] as String),
        recurrence: m['recurrence'] as String,
        remindDaysBefore: m['remind_days_before'] as int,
        endDate: m['end_date'] == null ? null : parseDateKey(m['end_date'] as String),
        isActive: (m['is_active'] as int) == 1,
        debtAccountId: m['debt_account_id'] as int?,
      );

  /// تاريخ الاستحقاق رقم [n] (0 = الأول).
  DateTime? occurrence(int n) {
    final f = firstDueDate;
    DateTime addMonths(int months) {
      final target = DateTime(f.year, f.month + months, 1);
      final lastDay = DateTime(target.year, target.month + 1, 0).day;
      return DateTime(target.year, target.month, f.day > lastDay ? lastDay : f.day);
    }

    switch (recurrence) {
      case 'once':
        return n == 0 ? f : null;
      case 'weekly':
        return DateTime(f.year, f.month, f.day + 7 * n);
      case 'monthly':
        return addMonths(n);
      case 'quarterly':
        return addMonths(3 * n);
      case 'semiannual':
        return addMonths(6 * n);
      case 'yearly':
        return addMonths(12 * n);
    }
    return null;
  }
}

enum ReminderStatus { pending, overdue, paid, skipped }

class Reminder {
  final int id;
  final int billId;
  final String billName;
  final DateTime dueDate;
  final DateTime remindDate;
  final int amount;
  final String rawStatus;
  final DateTime? paidDate;

  /// حساب الدين لو الاستحقاق قسط، والحساب المعتاد للدفع.
  final int? debtAccountId;
  final int? billAccountId;

  /// تكرار الفاتورة ('once' = مرة واحدة).
  final String billRecurrence;

  const Reminder(this.id, this.billId, this.billName, this.dueDate, this.remindDate, this.amount, this.rawStatus, this.paidDate,
      {this.debtAccountId, this.billAccountId, this.billRecurrence = 'monthly'});

  bool get isInstallment => debtAccountId != null;
  bool get isRecurring => billRecurrence != 'once';

  /// "متأخر" لا يُخزَّن، بل يُحسب: غير مدفوع وتاريخ استحقاقه قبل اليوم.
  ReminderStatus statusOn(DateTime today) {
    if (rawStatus == 'paid') return ReminderStatus.paid;
    if (rawStatus == 'skipped') return ReminderStatus.skipped;
    final t = DateTime(today.year, today.month, today.day);
    return dueDate.isBefore(t) ? ReminderStatus.overdue : ReminderStatus.pending;
  }

  int daysLate(DateTime today) {
    final t = DateTime(today.year, today.month, today.day);
    return t.difference(dueDate).inDays;
  }

  factory Reminder.fromMap(Map<String, Object?> m) => Reminder(
        m['id'] as int,
        m['bill_id'] as int,
        m['bill_name'] as String,
        parseDateKey(m['due_date'] as String),
        parseDateKey(m['remind_date'] as String),
        m['amount'] as int,
        m['status'] as String,
        m['paid_date'] == null ? null : parseDateKey(m['paid_date'] as String),
        debtAccountId: m['debt_account_id'] as int?,
        billAccountId: m['bill_account_id'] as int?,
        billRecurrence: m['bill_recurrence'] as String,
      );
}

class CategoryTotal {
  final int categoryId;
  final String name;
  final String icon;
  final int color;
  final int total;

  /// عدد الحركات في الفئة.
  final int count;
  const CategoryTotal(this.categoryId, this.name, this.icon, this.color, this.total, {this.count = 0});
}

class PeriodSummary {
  final FinancialPeriod period;
  final int income;
  final int expense;
  final int saving;
  final List<CategoryTotal> expenseByCategory;
  final List<CategoryTotal> incomeByCategory;
  const PeriodSummary(this.period, this.income, this.expense, this.saving, this.expenseByCategory, this.incomeByCategory);

  int get net => income - expense - saving;
}

/// ميزانية مقترحة من متوسط الصرف في الشهور اللي فاتت.
class BudgetSuggestion {
  final Category category;
  final int amount;
  const BudgetSuggestion(this.category, this.amount);

  String get key => 'budget:${category.id}';
}

/// كل اللي اتغير بحذف حركة، عشان نقدر نرجّعها زي ما كانت.
class DeletedTransaction {
  final Map<String, Object?> row;
  final List<Map<String, Object?>> reminders;
  final List<int> importIds;
  final Map<String, Object?>? goal;
  const DeletedTransaction(this.row, this.reminders, this.importIds, this.goal);
}

class BudgetStatus {
  final int id;
  final int categoryId;
  final String categoryName;
  final String icon;
  final int color;
  final int limit;
  final int spent;

  /// بنود الميزانية. فاضية = الفئة كلها.
  final List<int> itemIds;
  final List<String> itemNames;
  const BudgetStatus(this.categoryId, this.categoryName, this.icon, this.color, this.limit, this.spent,
      {this.id = 0, this.itemIds = const [], this.itemNames = const []});

  bool get isWholeCategory => itemIds.isEmpty;

  /// اسم الميزانية: الفئة، أو البنود ومعاها الفئة (مثلاً "خضار + فاكهة • طعام").
  String get name => isWholeCategory ? categoryName : '${itemNames.join(' + ')} • $categoryName';

  /// هل مصروف على [categoryId]/[itemId] بيتحسب في الميزانية دي.
  bool covers(int? categoryId, int? itemId) =>
      categoryId == this.categoryId && (isWholeCategory || (itemId != null && itemIds.contains(itemId)));

  double get ratio => limit == 0 ? 0 : spent / limit;
  int get remaining => limit - spent;
  bool get isOver => spent > limit;
  bool get isNear => !isOver && ratio >= 0.8;
}

class MonthTotals {
  final FinancialPeriod period;
  final int income;
  final int expense;
  const MonthTotals(this.period, this.income, this.expense);
}

/// حركة سابقة تتقترح وانت بتكتب: اختيارها يملا النوع والفئة والبند والحساب والمبلغ.
class TxTemplate {
  const TxTemplate({
    required this.label,
    required this.type,
    required this.amount,
    required this.count,
    required this.lastDate,
    this.note,
    this.categoryId,
    this.itemId,
    this.accountId,
    this.toAccountId,
    this.detail,
  });

  /// اللي بيظهر في الاقتراح: الملاحظة، أو البند، أو الفئة.
  final String label;
  final TxType type;

  /// مبلغ آخر مرة.
  final int amount;
  final int count;
  final DateTime lastDate;
  final String? note;
  final int? categoryId;
  final int? itemId;
  final int? accountId;
  final int? toAccountId;

  /// سطر توضيحي: الفئة/البند والحساب.
  final String? detail;

  /// تطبيع للبحث العربي: أ إ آ ← ا، ة ← ه، ى ← ي، من غير تشكيل.
  static String fold(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp('[\u064B-\u0652\u0640]'), '')
      .trim();

  /// اقتراحات للنص [query]: اللي بيبدأ بيه الأول، وبعدين الأكتر استخداماً والأحدث.
  static List<TxTemplate> match(List<TxTemplate> all, String query, {int limit = 6}) {
    final q = fold(query);
    if (q.isEmpty) return const [];
    final hits = <(int, TxTemplate)>[];
    for (final t in all) {
      final words = fold('${t.label} ${t.detail ?? ''}');
      final label = fold(t.label);
      if (label.startsWith(q)) {
        hits.add((0, t));
      } else if (label.split(' ').any((w) => w.startsWith(q))) {
        hits.add((1, t));
      } else if (words.contains(q)) {
        hits.add((2, t));
      }
    }
    hits.sort((a, b) {
      if (a.$1 != b.$1) return a.$1 - b.$1;
      if (a.$2.count != b.$2.count) return b.$2.count - a.$2.count;
      return b.$2.lastDate.compareTo(a.$2.lastDate);
    });
    return hits.take(limit).map((h) => h.$2).toList();
  }
}

/// معايير البحث في الحركات. كل الحقول اختيارية.
class TxFilter {
  final String query;
  final TxType? type;
  final int? accountId;
  final int? categoryId;
  final DateTime? from;
  final DateTime? to;
  const TxFilter({this.query = '', this.type, this.accountId, this.categoryId, this.from, this.to});

  bool get isEmpty => query.trim().isEmpty && type == null && accountId == null && categoryId == null;
}

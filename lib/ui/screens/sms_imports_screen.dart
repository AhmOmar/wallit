import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../services/sms_inbox.dart';
import '../../state/app_state.dart';
import '../look_theme.dart';
import '../widgets/icon_picker.dart';
import 'add_transaction_screen.dart';
import '../../l10n/l10n.dart';

/// عمليات اتقرت من رسايل البنوك ومستنية تأكيدك قبل ما تتسجل.
class SmsImportsScreen extends StatefulWidget {
  const SmsImportsScreen({super.key});

  @override
  State<SmsImportsScreen> createState() => _SmsImportsScreenState();
}

class _SmsImportsScreenState extends State<SmsImportsScreen> with WidgetsBindingObserver {
  List<SmsImport>? _items;
  SourcesStatus? _status;
  bool _scanning = false;

  /// طلبنا صلاحية الرسايل وأندرويد رفضها: نوري خطوات فتحها من الإعدادات.
  bool _smsDenied = false;
  AppState? _state;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _state = context.read<AppState>()..addListener(_load);
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _state?.removeListener(_load);
    super.dispose();
  }

  /// راجع من الإعدادات بعد ما فعّل الصلاحية: نحدّث الحالة ونقرا على طول.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _init();
  }

  Future<void> _init() async {
    final st = await SmsInbox.status();
    if (!mounted) return;
    setState(() {
      _status = st;
      if (st.smsGranted) _smsDenied = false;
    });
    if (st.anySource) await _scan(silent: true);
    await _load();
  }

  Future<void> _load() async {
    final items = await _state!.repo.getPendingImports();
    if (mounted) setState(() => _items = items);
  }

  Future<void> _allowSms() async {
    final ok = await SmsInbox.requestPermission();
    if (!mounted) return;
    setState(() => _smsDenied = !ok);
    if (ok) await _init();
  }

  Future<void> _scan({bool silent = false}) async {
    final messenger = ScaffoldMessenger.of(context);
    if (_scanning) return;
    setState(() => _scanning = true);
    try {
      final added = await _state!.importSms((since) => SmsInbox.read(since: since));
      if (!silent) {
        messenger.showSnackBar(SnackBar(content: Text(added == 0 ? tr('مفيش عمليات جديدة') : tr('لقيت {0} عملية جديدة', [added]))));
      }
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(tr('تعذر قراءة الرسايل'))));
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final items = _items;
    final st = _status;
    final scan = s.lastScan;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('عمليات من رسايل البنوك')),
        actions: [
          if (st?.anySource ?? false)
            IconButton(
              tooltip: tr('اقرا الرسايل دلوقتي'),
              onPressed: _scanning ? null : () => _scan(),
              icon: _scanning
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.refresh),
            ),
        ],
      ),
      body: items == null || st == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                if (!st.android)
                  _Info(icon: Icons.sms_failed_outlined, text: tr('قراءة رسايل البنوك وإشعارات التطبيقات متاحة على أندرويد بس.'))
                else ...[
                  _SourceTile(
                    icon: Icons.sms_outlined,
                    title: tr('رسايل البنوك (SMS)'),
                    on: st.smsGranted,
                    subtitle: !st.smsSupported
                        ? tr('نسخة Google Play مش مسموح لها تقرا الرسايل. فعّل إشعارات التطبيقات بدلها.')
                        : st.smsGranted
                            ? tr('مفعّلة')
                            : tr('الرسايل بتتقري على موبايلك بس ومبتطلعش منه.'),
                    action: st.smsSupported && !st.smsGranted
                        ? FilledButton(onPressed: _allowSms, child: Text(tr('اسمح')))
                        : null,
                  ),
                  if (st.smsSupported && !st.smsGranted && (_smsDenied || st.smsBlocked)) _SmsBlockedGuide(st),
                  if (st.smsGranted && st.isXiaomi && scan != null && scan.recognized == 0) _XiaomiHint(),
                  _SourceTile(
                    icon: Icons.notifications_active_outlined,
                    title: tr('إشعارات التطبيقات'),
                    on: st.notifications,
                    subtitle: st.notifications
                        ? tr('مفعّلة: إنستاباي والمحافظ وتطبيقات البنوك والتقسيط')
                        : tr('لعمليات إنستاباي والمحافظ وتطبيقات البنوك اللي بتوصل إشعار مش رسالة.'),
                    action: st.notifications
                        ? null
                        : FilledButton.tonal(onPressed: SmsInbox.openNotificationSettings, child: Text(tr('فعّل'))),
                  ),
                  if (!st.notifications)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                      child: Text(
                        tr('هتفتح صفحة "الوصول للإشعارات": شغّل Walletak. لو مكتوب إنه مقيّد، افتح معلومات التطبيق واضغط "إزالة القيود" في الشريط الأحمر (أو النقط التلاتة ← السماح بالإعدادات المقيدة)، وبعدين ارجع فعّله.'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  if (scan != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                      child: Text(
                        tr('آخر قراءة: {0} رسالة وإشعار، اتعرف منهم على {1} عملية، الجديد {2}.',
                            [scan.read, scan.recognized, scan.added]),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  if (st.anySource)
                    _Info(
                      icon: Icons.credit_card,
                      text: tr('التطبيق بيطابق آخر 4 أرقام في الرسالة مع الحساب. اكتبهم في "تعديل الحساب"، أو أول ما تأكد عملية من كارت جديد هنربطه لك.'),
                    ),
                ],
                if (items.isEmpty && (st.anySource))
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Center(child: Text(tr('مفيش عمليات مستنية تأكيد'))),
                  ),
                for (final i in items) _ImportTile(i, s),
              ],
            ),
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({required this.icon, required this.title, required this.on, required this.subtitle, this.action});
  final IconData icon;
  final String title;
  final bool on;
  final String subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: ListTile(
          leading: IconBadge(icon: icon, color: on ? LookTheme.of(context).positive : Theme.of(context).colorScheme.outline),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: action ?? Icon(Icons.check_circle, color: on ? LookTheme.of(context).positive : null),
        ),
      );
}

/// أندرويد 13 وأحدث بيمنع صلاحية الرسايل للتطبيقات اللي اتسطبت برّه Google Play لحد ما المستخدم يسمح بالإعدادات المقيدة.
class _SmsBlockedGuide extends StatelessWidget {
  const _SmsBlockedGuide(this.st);
  final SourcesStatus st;

  @override
  Widget build(BuildContext context) => _Info(
        icon: Icons.lock_outline,
        text: [
          tr('أندرويد منع صلاحية الرسايل لأن التطبيق متسطب من برّه Google Play. افتحها كده:'),
          tr('1. اضغط "افتح إعدادات التطبيق" تحت.'),
          tr('2. لو فيه شريط أحمر "التطبيق مقيّد" اضغط "إزالة القيود". لو مفيش، النقط التلاتة فوق ← "السماح بالإعدادات المقيدة". وأكّد بالبصمة.'),
          tr('3. الأذونات ← الرسائل القصيرة ← سماح.'),
          if (st.isXiaomi) tr('4. على شاومي: الأذونات ← أذونات أخرى ← فعّل "قراءة رسائل الخدمة" كمان.'),
          tr('وارجع هنا، هنقرا الرسايل على طول.'),
        ].join('\n'),
        action: FilledButton.icon(
          onPressed: SmsInbox.openAppSettings,
          icon: const Icon(Icons.settings_outlined),
          label: Text(tr('افتح إعدادات التطبيق')),
        ),
      );
}

/// شاومي بتخبّي رسايل البنوك ("رسائل الخدمة") عن التطبيقات حتى بعد صلاحية الرسايل.
class _XiaomiHint extends StatelessWidget {
  @override
  Widget build(BuildContext context) => _Info(
        icon: Icons.info_outline,
        text: tr('مفيش عمليات اتعرف عليها. على موبايلات شاومي لازم تفعّل كمان: معلومات التطبيق ← الأذونات ← أذونات أخرى ← "قراءة رسائل الخدمة".'),
        action: OutlinedButton(onPressed: SmsInbox.openAppSettings, child: Text(tr('افتح إعدادات التطبيق'))),
      );
}

class _Info extends StatelessWidget {
  const _Info({required this.icon, required this.text, this.action});
  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.all(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(child: Text(text)),
              ]),
              if (action != null) ...[const SizedBox(height: 12), action!],
            ],
          ),
        ),
      );
}

class _ImportTile extends StatelessWidget {
  const _ImportTile(this.i, this.s);
  final SmsImport i;
  final AppState s;

  @override
  Widget build(BuildContext context) {
    final account = s.accountById(i.accountId);
    final color = i.isDebit ? LookTheme.of(context).negative : LookTheme.of(context).positive;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: IconBadge(icon: i.isDebit ? Icons.arrow_upward : Icons.arrow_downward, color: color),
        title: Text(i.merchant ?? i.bank ?? i.sender),
        subtitle: Text([
          account?.name ?? (i.last4 != null ? tr('كارت {0} مش متربط بحساب', [i.last4]) : tr('اختار الحساب')),
          DateFormat('d MMM • h:mm a', lc).format(i.receivedAt),
        ].join(' • ')),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s.fmt(i.amount, sign: i.isDebit ? '-' : '+'),
                style: TextStyle(fontWeight: FontWeight.bold, color: color)),
            IconButton(
              tooltip: tr('تجاهل'),
              icon: const Icon(Icons.close),
              onPressed: () => s.run((r) => r.ignoreImport(i.id)),
            ),
          ],
        ),
        onTap: () => openSmsImport(context, i),
      ),
    );
  }
}

/// يفتح شاشة الحركة متعبية من الرسالة: مصروف أو دخل، سحب ATM تحويل للنقدي، وأي إضافة لحساب دين سداد.
Future<void> openSmsImport(BuildContext context, SmsImport i) async {
  final s = context.read<AppState>();
  if (!s.ensurePremium()) return;
  final account = s.accountById(i.accountId);
  // اقتراح فئة مصروف ميتطبقش على رسالة إضافة، والعكس (مثلاً رجوع فلوس من محل).
  final found = await s.repo.suggestionFor(i.merchant);
  final suggestion =
      s.categoryById(found?.categoryId)?.type == (i.isDebit ? 'expense' : 'income') ? found : null;
  final isAtm = RegExp(r'\bATM\b|سحب نقد|سحب من ماكينة|ماكينة الصراف', caseSensitive: false).hasMatch(i.body);
  final cash = s.accounts.where((a) => a.type == 'cash').firstOrNull;

  TxType type;
  int? from = account?.id;
  int? to;
  if (i.isDebit && isAtm && cash != null && cash.id != account?.id) {
    type = TxType.transfer;
    to = cash.id;
  } else if (!i.isDebit && (account?.isLiability ?? false)) {
    type = TxType.transfer;
    from = AddTransactionScreen.externalSource;
    to = account!.id;
  } else {
    type = i.isDebit ? TxType.expense : TxType.income;
  }
  if (!context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => AddTransactionScreen(
        fromSms: i,
        initialType: type,
        initialAccountId: from,
        initialToAccountId: to,
        initialCategoryId: suggestion?.categoryId,
        initialItemId: suggestion?.itemId,
      ),
    ),
  );
}

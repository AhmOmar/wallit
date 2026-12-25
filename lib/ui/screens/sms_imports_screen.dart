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

class _SmsImportsScreenState extends State<SmsImportsScreen> {
  List<SmsImport>? _items;
  ({bool supported, bool granted})? _status;
  bool _scanning = false;
  AppState? _state;

  @override
  void initState() {
    super.initState();
    _state = context.read<AppState>()..addListener(_load);
    _init();
  }

  @override
  void dispose() {
    _state?.removeListener(_load);
    super.dispose();
  }

  Future<void> _init() async {
    final st = await SmsInbox.status();
    if (mounted) setState(() => _status = st);
    if (st.granted) await _scan(silent: true);
    await _load();
  }

  Future<void> _load() async {
    final items = await _state!.repo.getPendingImports();
    if (mounted) setState(() => _items = items);
  }

  Future<void> _scan({bool silent = false}) async {
    final messenger = ScaffoldMessenger.of(context);
    var st = _status ?? await SmsInbox.status();
    if (!st.granted) {
      final ok = await SmsInbox.requestPermission();
      st = (supported: st.supported, granted: ok);
      if (mounted) setState(() => _status = st);
      if (!ok) return;
    }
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
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('عمليات من رسايل البنوك')),
        actions: [
          if (st?.supported ?? false)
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
                if (!st.supported)
                  _Info(
                    icon: Icons.sms_failed_outlined,
                    text: tr('قراءة رسايل البنوك متاحة في نسخة أندرويد اللي بتتحمل من موقعنا. نسخة Google Play وآيفون مش مسموح لها تقرا الرسايل.'),
                  )
                else if (!st.granted)
                  _Info(
                    icon: Icons.sms_outlined,
                    text: tr('اسمح للتطبيق يقرا الرسايل عشان يطلّع عمليات البنك لوحده. الرسايل بتتقري على موبايلك بس ومبتطلعش منه.'),
                    action: FilledButton(onPressed: () => _scan(), child: Text(tr('اسمح بقراءة الرسايل'))),
                  )
                else
                  _Info(
                    icon: Icons.credit_card,
                    text: tr('التطبيق بيطابق آخر 4 أرقام في الرسالة مع الحساب. اكتبهم في "تعديل الحساب"، أو أول ما تأكد عملية من كارت جديد هنربطه لك.'),
                  ),
                if (items.isEmpty && st.granted)
                  Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: Text(tr('مفيش عمليات مستنية تأكيد'))),
                  ),
                for (final i in items) _ImportTile(i, s),
              ],
            ),
    );
  }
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

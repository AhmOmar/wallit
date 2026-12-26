import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../widgets/icon_picker.dart';
import '../widgets/icons.dart';
import 'add_transaction_screen.dart';
import '../look_theme.dart';
import '../../l10n/l10n.dart';

/// جزء حساب الدين في تفاصيل الحساب: الحد الائتماني، أزرار السداد والشراء بالتقسيط، وخطط الأقساط.
class DebtPanel extends StatefulWidget {
  const DebtPanel(this.account, {super.key});
  final Account account;

  @override
  State<DebtPanel> createState() => _DebtPanelState();
}

class _DebtPanelState extends State<DebtPanel> {
  List<InstallmentPlan>? _plans;
  AppState? _state;

  @override
  void initState() {
    super.initState();
    _state = context.read<AppState>()..addListener(_load);
    _load();
  }

  @override
  void dispose() {
    _state?.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final plans = await _state!.repo.getInstallmentPlans(widget.account.id);
    if (mounted) setState(() => _plans = plans);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final a = widget.account;
    final credit = s.creditOf(a);
    final theme = Theme.of(context);
    final f = DateFormat('d MMM yyyy', lc);
    final plans = _plans ?? const <InstallmentPlan>[];
    final next = plans.where((p) => !p.isDone).firstOrNull;
    final barColor = credit.isOver
        ? theme.colorScheme.error
        : credit.isNear
            ? const Color(0xFFF59E0B)
            : theme.colorScheme.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (credit.limit != null)
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(tr('الحد الائتماني {0}', [s.fmt(credit.limit!)]), style: theme.textTheme.titleSmall)),
                      Text('${(credit.ratio * 100).round()}%', style: TextStyle(color: barColor, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(value: credit.ratio.clamp(0, 1).toDouble(), minHeight: 8, color: barColor),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    credit.isOver
                        ? tr('متجاوز الحد بـ {0}', [s.fmt(-credit.available!)])
                        : tr('المتاح للاستخدام: {0}', [s.fmt(credit.available!)]),
                    style: TextStyle(color: credit.isOver ? theme.colorScheme.error : null),
                  ),
                ],
              ),
            ),
          ),
        if (next != null)
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: ListTile(
              leading: const Icon(Icons.event_repeat_outlined),
              title: Text(tr('القسط الجاي: {0}', [s.fmt(next.nextAmount ?? 0)])),
              subtitle: Text('${next.bill.name} • ${f.format(next.nextDue!)}'),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () {
                    if (!s.ensurePremium()) return;
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => AddTransactionScreen(initialType: TxType.transfer, initialToAccountId: a.id),
                      ),
                    );
                  },
                  icon: const Icon(Icons.payments_outlined),
                  label: Text(tr('سداد')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => showInstallmentForm(context, a),
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text(tr('شراء بالتقسيط')),
                ),
              ),
            ],
          ),
        ),
        if (plans.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(tr('خطط الأقساط'), style: theme.textTheme.titleMedium),
          ),
          for (final p in plans)
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: ListTile(
                title: Text(p.bill.name),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.isDone
                        ? tr('اتسددت بالكامل ({0} قسط)', [p.count])
                        : tr('مدفوع {0} من {1} • الجاي {2}', [p.paidCount, p.count, f.format(p.nextDue!)])),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(value: p.count == 0 ? 0 : p.paidCount / p.count, minHeight: 4),
                  ],
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(s.fmt(p.remaining), style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text(tr('متبقي'), style: theme.textTheme.labelSmall),
                  ],
                ),
                onLongPress: () => confirmCancelPlan(context, billId: p.bill.id, name: p.bill.name),
              ),
            ),
        ],
        const SizedBox(height: 8),
      ],
    );
  }
}

/// تأكيد إلغاء خطة أقساط، من شاشة الحساب أو من شاشة الفواتير.
Future<void> confirmCancelPlan(BuildContext context, {required int billId, required String name}) async {
  final s = context.read<AppState>();
  if (!s.ensurePremium()) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(tr('إلغاء خطة "{0}"؟', [name])),
      content: Text(tr('الأقساط الجاية هتختفي من الفواتير، والأقساط المدفوعة تفضل في السجل. لو سددت الباقي مرة واحدة سجّله "سداد" الأول.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('رجوع'))),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('إلغاء الخطة'))),
      ],
    ),
  );
  if (ok == true) await s.run((r) => r.deactivateBill(billId));
}

/// نموذج شراء بالتقسيط على حساب دين.
Future<void> showInstallmentForm(BuildContext context, Account account) async {
  if (!context.read<AppState>().ensurePremium()) return;
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _InstallmentForm(account),
  );
}

class _InstallmentForm extends StatefulWidget {
  const _InstallmentForm(this.account);
  final Account account;

  @override
  State<_InstallmentForm> createState() => _InstallmentFormState();
}

class _InstallmentFormState extends State<_InstallmentForm> {
  final _name = TextEditingController();
  final _amount = TextEditingController();
  int _months = 6;
  DateTime _purchase = DateTime.now();
  late DateTime _firstDue = DateTime(_purchase.year, _purchase.month + 1, _purchase.day);
  Category? _category;
  int? _payFrom;
  bool _recordPurchase = true;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    final normal = s.accounts.where((a) => !a.isLiability).toList();
    _payFrom = normal.where((a) => a.id == s.settings.defaultAccountId).firstOrNull?.id ?? normal.firstOrNull?.id;
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = context.read<AppState>();
    final total = Money.parse(_amount.text);
    final name = _name.text.trim();
    if (name.isEmpty || total == null || total == 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('اكتب اسم المشتريات والمبلغ'))));
      return;
    }
    if (_recordPurchase && _category == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('اختر الفئة'))));
      return;
    }
    await s.run((r) => r.addInstallmentPlan(
          debtAccountId: widget.account.id,
          name: name,
          totalAmount: total,
          months: _months,
          firstDueDate: _firstDue,
          purchaseDate: _purchase,
          recordPurchase: _recordPurchase,
          categoryId: _category?.id,
          payFromAccountId: _payFrom,
        ));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final df = DateFormat('d MMMM yyyy', lc);
    final total = Money.parse(_amount.text) ?? 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(tr('شراء بالتقسيط على {0}', [widget.account.name]), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              autofocus: true,
              decoration: InputDecoration(labelText: tr('المشتريات (مثال: موبايل)'), border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: tr('إجمالي المبلغ بالتقسيط'),
                helperText: tr('شامل الفوايد والمصاريف الإدارية'),
                suffixText: Currencies.byCode(s.settings.currencyCode).symbol,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _months,
              decoration: InputDecoration(
                labelText: tr('عدد الشهور'),
                helperText: total > 0 ? tr('القسط الشهري حوالي {0}', [s.fmt(total ~/ _months)]) : null,
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final m in const [1, 2, 3, 4, 5, 6, 9, 10, 12, 15, 18, 24, 30, 36, 48, 60])
                  DropdownMenuItem(value: m, child: Text(tr('{0} شهر', [m]))),
              ],
              onChanged: (v) => setState(() => _months = v!),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _recordPurchase,
              onChanged: (v) => setState(() => _recordPurchase = v),
              title: Text(tr('سجّل المشتريات كمصروف')),
              subtitle: Text(_recordPurchase
                  ? tr('المبلغ كله يتسجل مصروف النهارده ويزود الدين، والأقساط سداد للحساب.')
                  : tr('لخطة قديمة: دينها محسوب أصلاً في رصيد الحساب، فبنتابع الأقساط بس.')),
            ),
            if (_recordPurchase) ...[
              DropdownButtonFormField<Category>(
                initialValue: _category,
                decoration: InputDecoration(labelText: tr('الفئة'), border: OutlineInputBorder()),
                items: [
                  for (final c in s.categoriesOf('expense'))
                    DropdownMenuItem(
                      value: c,
                      child: Row(children: [
                        Icon(iconFor(c.icon), size: 18, color: Color(c.color)),
                        const SizedBox(width: 8),
                        Text(c.name),
                      ]),
                    ),
                ],
                onChanged: (v) => setState(() => _category = v),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('تاريخ الشراء')),
                subtitle: Text(df.format(_purchase)),
                trailing: const Icon(Icons.edit_calendar_outlined),
                onTap: () async {
                  final d = await showDatePicker(
                      context: context, initialDate: _purchase, firstDate: DateTime(2000), lastDate: DateTime(2100));
                  if (d != null) setState(() => _purchase = d);
                },
              ),
            ],
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('ميعاد أول قسط')),
              subtitle: Text(df.format(_firstDue)),
              trailing: const Icon(Icons.edit_calendar_outlined),
              onTap: () async {
                final d = await showDatePicker(
                    context: context, initialDate: _firstDue, firstDate: DateTime(2000), lastDate: DateTime(2100));
                if (d != null) setState(() => _firstDue = d);
              },
            ),
            DropdownButtonFormField<int?>(
              initialValue: _payFrom,
              decoration: InputDecoration(labelText: tr('بتسدد الأقساط عادةً من'), border: OutlineInputBorder()),
              items: [
                DropdownMenuItem<int?>(value: null, child: Text(tr('مصدر خارجي (من برّه التطبيق)'))),
                for (final a in s.accounts.where((a) => !a.isLiability))
                  DropdownMenuItem<int?>(value: a.id, child: Text(a.name)),
              ],
              onChanged: (v) => setState(() => _payFrom = v),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check), label: Text(tr('حفظ الخطة'))),
          ],
        ),
      ),
    );
  }
}

/// مصدر سداد قسط: حساب من التطبيق أو مصدر خارجي.
class PaySource {
  const PaySource(this.accountId);
  final int? accountId;
  bool get isExternal => accountId == null;
}

/// يسأل المستخدم دفع القسط منين. يرجع null لو قفل من غير اختيار.
Future<PaySource?> pickPaySource(BuildContext context, {int? suggested}) {
  final s = context.read<AppState>();
  final accounts = s.accounts.where((a) => !a.isLiability).toList();
  return showModalBottomSheet<PaySource>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(title: Text(tr('دفعت القسط منين؟'))),
          for (final a in accounts)
            ListTile(
              leading: IconBadge(icon: iconFor(a.icon), color: Color(a.color)),
              title: Text(a.name),
              subtitle: Text(s.fmt(s.balanceOf(a.id)), style: TextStyle(color: LookTheme.of(context).amount(s.balanceOf(a.id)))),
              trailing: a.id == suggested ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(c, PaySource(a.id)),
            ),
          ListTile(
            leading: const Icon(Icons.output_outlined),
            title: Text(tr('مصدر خارجي')),
            subtitle: Text(tr('فلوس من برّه التطبيق، متتحسبش مصروف')),
            trailing: suggested == null ? const Icon(Icons.check) : null,
            onTap: () => Navigator.pop(c, const PaySource(null)),
          ),
        ],
      ),
    ),
  );
}

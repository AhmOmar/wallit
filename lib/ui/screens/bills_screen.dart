import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../data/models.dart';
import '../../services/recurring_detector.dart';
import '../../state/app_state.dart';
import '../widgets/icons.dart';
import 'debt_panel.dart';
import '../../l10n/l10n.dart';

/// الفواتير والالتزامات: المتأخرة أولاً ثم القادمة خلال 30 يوماً.
class BillsScreen extends StatelessWidget {
  const BillsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final today = DateTime.now();
    final f = DateFormat('d MMM yyyy', lc);
    return Scaffold(
      appBar: AppBar(title: Text(tr('الفواتير والالتزامات'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (_) => const _AddBillSheet(),
        ),
        icon: const Icon(Icons.add_alert_outlined),
        label: Text(tr('فاتورة جديدة')),
      ),
      body: s.openReminders.isEmpty && s.recurring.isEmpty
          ? Center(child: Text(tr('لا توجد فواتير مستحقة خلال 30 يوماً')))
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                for (final r in s.recurring) _RecurringCard(key: ValueKey(r.key), r),
                if (s.recurring.isNotEmpty && s.openReminders.isEmpty)
                  Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text(tr('لا توجد فواتير مستحقة خلال 30 يوماً'))),
                  ),
                for (final r in s.openReminders)
                  Builder(builder: (context) {
                    final late = r.statusOn(today) == ReminderStatus.overdue;
                    final days = r.daysLate(today);
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      color: late ? Theme.of(context).colorScheme.errorContainer : null,
                      child: ListTile(
                        leading: Icon(late
                            ? Icons.warning_amber_rounded
                            : r.isInstallment
                                ? Icons.event_repeat_outlined
                                : Icons.event_note_outlined),
                        title: Text(r.isInstallment
                            ? tr('قسط {0} • {1}', [r.billName, s.accountById(r.debtAccountId)?.name ?? ''])
                            : r.billName),
                        subtitle: Text(late
                            ? tr('متأخرة {0} يوم • كانت مستحقة {1}', [days, f.format(r.dueDate)])
                            : days == 0
                                ? tr('مستحقة اليوم')
                                : tr('تستحق {0} (بعد {1} يوم)', [f.format(r.dueDate), -days])),
                        contentPadding: const EdgeInsetsDirectional.only(start: 16),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(s.fmt(r.amount), style: const TextStyle(fontWeight: FontWeight.bold)),
                              InkWell(
                                onTap: () async {
                                  if (!r.isInstallment) {
                                    await s.run((repo) => repo.markReminderPaid(r.id));
                                    return;
                                  }
                                  if (!s.ensurePremium()) return;
                                  final src = await pickPaySource(context, suggested: r.billAccountId);
                                  if (src == null) return;
                                  await s.run((repo) =>
                                      repo.markReminderPaid(r.id, accountId: src.accountId, external: src.isExternal));
                                },
                                child: Padding(
                                  padding: EdgeInsets.only(top: 4),
                                  child: Text(tr('تم الدفع ✓'), style: TextStyle(color: Colors.teal)),
                                ),
                              ),
                            ],
                          ),
                          _BillMenu(r),
                        ]),
                      ),
                    );
                  }),
              ],
            ),
    );
  }
}

/// قائمة ⋮ على كل فاتورة: إلغاء الموعد ده بس، أو إيقاف الفاتورة كلها.
class _BillMenu extends StatelessWidget {
  const _BillMenu(this.r);
  final Reminder r;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<void Function()>(
      tooltip: tr('خيارات الفاتورة'),
      icon: const Icon(Icons.more_vert),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        if (r.isInstallment)
          PopupMenuItem(
            value: () => confirmCancelPlan(context, billId: r.billId, name: r.billName),
            child: Text(tr('إلغاء الخطة')),
          )
        else ...[
          if (r.isRecurring)
            PopupMenuItem(
              value: () => _skip(context),
              child: Text(tr('إلغاء موعد {0} بس', [DateFormat('d MMMM', lc).format(r.dueDate)])),
            ),
          PopupMenuItem(
            value: () => _stop(context),
            child: Text(r.isRecurring ? tr('إيقاف الفاتورة كلها') : tr('إلغاء الفاتورة')),
          ),
        ],
      ],
    );
  }

  Future<void> _skip(BuildContext context) async {
    final s = context.read<AppState>();
    if (!s.ensurePremium()) return;
    final messenger = ScaffoldMessenger.of(context);
    await s.run((repo) => repo.skipReminder(r.id));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(tr('اتلغى موعد {0} من "{1}"', [DateFormat('d MMMM', lc).format(r.dueDate), r.billName])),
        action: SnackBarAction(label: tr('تراجع'), onPressed: () => s.run((repo) => repo.unskipReminder(r.id))),
      ));
  }

  Future<void> _stop(BuildContext context) async {
    final s = context.read<AppState>();
    if (!s.ensurePremium()) return;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(r.isRecurring ? tr('إيقاف "{0}"؟', [r.billName]) : tr('إلغاء "{0}"؟', [r.billName])),
        content: Text(r.isRecurring
            ? tr('كل مواعيدها اللي متدفعتش هتختفي، المتأخرة والجاية، ومش هتتكرر تاني. اللي اتدفع قبل كده هيفضل في السجل.')
            : tr('الفاتورة هتختفي من القائمة، ومش هيتسجل أي مصروف.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('رجوع'))),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(r.isRecurring ? tr('إيقاف الفاتورة') : tr('إلغاء الفاتورة')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    // "تراجع" عن إلغاء موعد سابق ممكن يرجّع موعد لفاتورة اتوقفت، فنشيله.
    messenger.hideCurrentSnackBar();
    await s.run((repo) => repo.deactivateBill(r.billId));
  }
}

/// اقتراح: مصروف بيتكرر كل شهر، تحوّله فاتورة بضغطة.
class _RecurringCard extends StatefulWidget {
  const _RecurringCard(this.r, {super.key});
  final RecurringSuggestion r;

  @override
  State<_RecurringCard> createState() => _RecurringCardState();
}

class _RecurringCardState extends State<_RecurringCard> {
  RecurringSuggestion get r => widget.r;

  /// يمنع إن ضغطتين ورا بعض يعملوا فاتورتين.
  bool _saving = false;

  Future<void> _convert() async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<AppState>().run((repo) => repo.billFromSuggestion(r));
      messenger.showSnackBar(SnackBar(content: Text(tr('اتعملت فاتورة "{0}" شهرية', [r.name]))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: scheme.primaryContainer.withValues(alpha: 0.5),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.auto_awesome, color: scheme.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(r.name, style: Theme.of(context).textTheme.titleMedium)),
            ]),
            const SizedBox(height: 4),
            Text(tr('بتدفعها كل شهر حوالي يوم {0} بمبلغ {1} ({2} مرات). تحب نعملها فاتورة ونفكرك بيها؟', [r.dayOfMonth, s.fmt(r.amount), r.occurrences])),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => s.run((repo) => repo.dismissSuggestion(r.key)),
                  child: Text(tr('لأ شكراً')),
                ),
                FilledButton.tonal(
                  onPressed: _saving ? null : _convert,
                  child: Text(tr('حوّلها فاتورة')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AddBillSheet extends StatefulWidget {
  const _AddBillSheet();

  @override
  State<_AddBillSheet> createState() => _AddBillSheetState();
}

class _AddBillSheetState extends State<_AddBillSheet> {
  final _name = TextEditingController();
  final _amount = TextEditingController();
  String _recurrence = 'monthly';
  int _remindBefore = 3;
  DateTime _due = DateTime.now();
  Category? _category;

  /// يمنع إن ضغطتين على "حفظ" يعملوا فاتورتين.
  bool _saving = false;

  Future<void> _save() async {
    final s = context.read<AppState>();
    final amount = Money.parse(_amount.text);
    if (_name.text.trim().isEmpty || amount == null || amount == 0) return;
    setState(() => _saving = true);
    try {
      await s.run((r) => r.addBill(
            name: _name.text.trim(),
            amount: amount,
            firstDueDate: _due,
            recurrence: _recurrence,
            remindDaysBefore: _remindBefore,
            categoryId: _category?.id,
            accountId: s.settings.defaultAccountId,
          ));
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('فاتورة / التزام جديد'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(controller: _name, decoration: InputDecoration(labelText: tr('الاسم (مثال: فاتورة الكهرباء)'))),
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: tr('المبلغ')),
            ),
            DropdownButtonFormField<Category>(
              initialValue: _category,
              decoration: InputDecoration(labelText: tr('الفئة')),
              items: [
                for (final c in s.categoriesOf('expense'))
                  DropdownMenuItem(value: c, child: Row(children: [Icon(iconFor(c.icon), size: 18), const SizedBox(width: 8), Text(c.name)])),
              ],
              onChanged: (v) => setState(() => _category = v),
            ),
            DropdownButtonFormField<String>(
              initialValue: _recurrence,
              decoration: InputDecoration(labelText: tr('التكرار')),
              items: [for (final e in recurrenceNames.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() => _recurrence = v!),
            ),
            DropdownButtonFormField<int>(
              initialValue: _remindBefore,
              decoration: InputDecoration(labelText: tr('التذكير قبل الاستحقاق')),
              items: [for (final d in [0, 1, 2, 3, 5, 7, 10]) DropdownMenuItem(value: d, child: Text(d == 0 ? tr('يوم الاستحقاق') : tr('قبل {0} يوم', [d])))],
              onChanged: (v) => setState(() => _remindBefore = v!),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('تاريخ الاستحقاق الأول')),
              subtitle: Text(DateFormat('d MMMM yyyy', lc).format(_due)),
              trailing: const Icon(Icons.edit_calendar_outlined),
              onTap: () async {
                final d = await showDatePicker(
                    context: context, initialDate: _due, firstDate: DateTime(2000), lastDate: DateTime(2100));
                if (d != null) setState(() => _due = d);
              },
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(tr('حفظ')),
            ),
          ],
        ),
      ),
    );
  }
}

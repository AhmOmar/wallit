import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../widgets/icons.dart';
import 'budgets_screen.dart';

/// إضافة حركة جديدة (دخل، مصروف، تحويل) أو تعديل حركة موجودة عند تمرير [existing].
class AddTransactionScreen extends StatefulWidget {
  const AddTransactionScreen({super.key, this.existing, this.initialAccountId, this.initialType});

  final TransactionRecord? existing;
  final int? initialAccountId;
  final TxType? initialType;

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  TxType _type = TxType.expense;
  Category? _category;
  Item? _item;
  int? _accountId;
  int? _toAccountId;
  DateTime _date = DateTime.now();

  bool get _isEdit => widget.existing != null;
  bool get _isSaving => _type == TxType.saving;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    final t = widget.existing;
    if (t != null) {
      _type = t.type;
      _amount.text = _plain(t.amount);
      _note.text = t.note ?? '';
      _date = t.date;
      _accountId = t.accountId;
      _toAccountId = t.toAccountId;
      _category = s.categoryById(t.categoryId);
      _item = _category?.items.where((i) => i.id == t.itemId).firstOrNull;
    } else {
      _type = widget.initialType ?? TxType.expense;
      _accountId = widget.initialAccountId ??
          s.accountById(s.settings.defaultAccountId)?.id ??
          (s.accounts.isEmpty ? null : s.accounts.first.id);
    }
  }

  static String _plain(int minor) {
    final v = Money.fromMinor(minor);
    return v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = Money.parse(_amount.text);
    if (amount == null || amount == 0) return _snack('أدخل مبلغاً صحيحاً');
    if (_type == TxType.transfer) {
      if (_accountId == null || _toAccountId == null) return _snack('اختر الحسابين');
      if (_accountId == _toAccountId) return _snack('لا يمكن التحويل لنفس الحساب');
    } else if (!_isSaving && _category == null) {
      return _snack('اختر الفئة');
    }
    final s = context.read<AppState>();
    final isTransfer = _type == TxType.transfer;
    if (_isEdit) {
      await s.run((r) => r.updateTransaction(
            widget.existing!.id,
            type: _type,
            amount: amount,
            date: _date,
            accountId: _accountId,
            toAccountId: isTransfer ? _toAccountId : null,
            categoryId: _category?.id,
            itemId: _item?.id,
            note: _note.text,
          ));
    } else {
      await s.run((r) => r.addTransaction(
            type: _type,
            amount: amount,
            date: _date,
            accountId: _accountId,
            toAccountId: isTransfer ? _toAccountId : null,
            categoryId: isTransfer ? null : _category?.id,
            itemId: isTransfer ? null : _item?.id,
            note: _note.text,
          ));
    }
    if (!mounted) return;
    final alert = _type == TxType.expense ? budgetAlertFor(s, _category?.id) : null;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context, true);
    if (alert != null) {
      messenger.showSnackBar(SnackBar(content: Text(alert), backgroundColor: const Color(0xFFB45309)));
    }
  }

  Future<void> _delete() async {
    final ok = await confirmDelete(context);
    if (ok != true || !mounted) return;
    await context.read<AppState>().run((r) => r.deleteTransaction(widget.existing!.id));
    if (mounted) Navigator.pop(context, true);
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Widget _accountPicker(AppState s, String label, int? value, ValueChanged<int?> onChanged) =>
      DropdownButtonFormField<int>(
        initialValue: s.accountById(value)?.id,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        items: [
          for (final a in s.accounts)
            DropdownMenuItem(
              value: a.id,
              child: Row(children: [
                Icon(iconFor(a.icon), size: 18, color: Color(a.color)),
                const SizedBox(width: 8),
                Text(a.name),
              ]),
            ),
        ],
        onChanged: onChanged,
      );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cats = s.categoriesOf(_type == TxType.income ? 'income' : 'expense');
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'تعديل الحركة' : 'حركة جديدة'),
        actions: [
          if (_isEdit) IconButton(tooltip: 'حذف', icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_isSaving)
            const Card(child: ListTile(leading: Icon(Icons.savings_outlined), title: Text('إيداع في هدف ادخار')))
          else
            SegmentedButton<TxType>(
              segments: const [
                ButtonSegment(value: TxType.expense, label: Text('مصروف'), icon: Icon(Icons.arrow_upward)),
                ButtonSegment(value: TxType.income, label: Text('دخل'), icon: Icon(Icons.arrow_downward)),
                ButtonSegment(value: TxType.transfer, label: Text('تحويل'), icon: Icon(Icons.swap_horiz)),
              ],
              selected: {_type},
              onSelectionChanged: (v) => setState(() {
                _type = v.first;
                _category = null;
                _item = null;
              }),
            ),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            autofocus: !_isEdit,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: theme.textTheme.headlineSmall,
            decoration: InputDecoration(
              labelText: 'المبلغ',
              suffixText: Currencies.byCode(s.settings.currencyCode).symbol,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          if (_type == TxType.transfer) ...[
            _accountPicker(s, 'من حساب', _accountId, (v) => setState(() => _accountId = v)),
            const SizedBox(height: 12),
            _accountPicker(s, 'إلى حساب', _toAccountId, (v) => setState(() => _toAccountId = v)),
            if (s.accounts.length < 2)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('أضف حساباً ثانياً من شاشة الحسابات لتتمكن من التحويل.',
                    style: TextStyle(color: theme.colorScheme.error)),
              ),
          ] else ...[
            if (!_isSaving) ...[
              Text('الفئة', style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in cats)
                    ChoiceChip(
                      avatar: Icon(iconFor(c.icon), size: 18, color: Color(c.color)),
                      label: Text(c.name),
                      selected: _category?.id == c.id,
                      onSelected: (_) => setState(() {
                        _category = c;
                        _item = null;
                      }),
                    ),
                ],
              ),
              if (_category != null && _category!.items.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('البند', style: theme.textTheme.labelLarge),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final i in _category!.items)
                      ChoiceChip(
                        avatar: Icon(iconFor(i.icon ?? _category!.icon), size: 18, color: Color(i.color ?? _category!.color)),
                        label: Text(i.name),
                        selected: _item?.id == i.id,
                        onSelected: (sel) => setState(() => _item = sel ? i : null),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
            ],
            if (s.accounts.length > 1 || _isEdit)
              _accountPicker(s, 'الحساب', _accountId, (v) => setState(() => _accountId = v)),
          ],
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: Text(DateFormat('EEEE d MMMM yyyy', 'ar').format(_date)),
            trailing: const Icon(Icons.edit_calendar_outlined),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (d != null) setState(() => _date = d);
            },
          ),
          TextField(
            controller: _note,
            decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check),
            label: Text(_isEdit ? 'حفظ التعديل' : 'حفظ'),
          ),
        ],
      ),
    );
  }
}

Future<bool?> confirmDelete(BuildContext context, {String title = 'حذف الحركة؟'}) => showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حذف')),
        ],
      ),
    );

/// يفتح شاشة تعديل الحركة.
Future<void> openTransactionEditor(BuildContext context, TransactionRecord t) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => AddTransactionScreen(existing: t)));

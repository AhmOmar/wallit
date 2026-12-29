import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../data/models.dart';
import '../../services/receipt_scanner.dart';
import '../../state/app_state.dart';
import 'metal_assets.dart';
import '../widgets/icons.dart';
import 'budgets_screen.dart';
import '../../l10n/l10n.dart';

/// إضافة حركة جديدة (دخل، مصروف، تحويل) أو تعديل حركة موجودة عند تمرير [existing].
class AddTransactionScreen extends StatefulWidget {
  const AddTransactionScreen({
    super.key,
    this.existing,
    this.initialAccountId,
    this.initialToAccountId,
    this.initialType,
    this.fromSms,
    this.initialCategoryId,
    this.initialItemId,
  });

  final TransactionRecord? existing;
  final int? initialAccountId;
  final int? initialToAccountId;
  final TxType? initialType;

  /// تأكيد عملية من رسالة بنك: المبلغ والتاريخ والملاحظة متعبيين منها، والحفظ بيربطها بالرسالة.
  final SmsImport? fromSms;
  final int? initialCategoryId;
  final int? initialItemId;

  /// قيمة "مصدر خارجي" في قائمة "من حساب" (معرّفات الحسابات تبدأ من 1).
  static const externalSource = 0;

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  final _noteFocus = FocusNode();

  /// حركات سابقة للإكمال التلقائي.
  List<TxTemplate> _templates = const [];
  TxType _type = TxType.expense;
  Category? _category;
  Item? _item;
  int? _accountId;
  int? _toAccountId;
  DateTime _date = DateTime.now();
  bool _rememberLast4 = true;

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
      _accountId = t.type == TxType.transfer && t.accountId == null ? AddTransactionScreen.externalSource : t.accountId;
      _toAccountId = t.toAccountId;
      _category = s.categoryById(t.categoryId);
      _item = _category?.items.where((i) => i.id == t.itemId).firstOrNull;
    } else {
      _type = widget.initialType ?? TxType.expense;
      _toAccountId = widget.initialToAccountId;
      // لو بنسدد دين: المصدر الافتراضي حساب عادي غير الحساب المستهدف.
      final candidates =
          s.accounts.where((a) => a.id != _toAccountId && (_toAccountId == null || !a.isLiability)).toList();
      _accountId = widget.initialAccountId ??
          candidates.where((a) => a.id == s.settings.defaultAccountId).firstOrNull?.id ??
          candidates.firstOrNull?.id ??
          (s.accounts.isEmpty ? null : s.accounts.first.id);
      final sms = widget.fromSms;
      if (sms != null) {
        _amount.text = _plain(sms.amount);
        _date = sms.receivedAt;
        _note.text = sms.merchant ?? '';
      }
      _category = s.categoryById(widget.initialCategoryId);
      _item = _category?.items.where((i) => i.id == widget.initialItemId).firstOrNull;
      if (widget.fromSms == null) {
        s.repo.transactionTemplates().then((t) {
          if (mounted) setState(() => _templates = t);
        });
      }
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
    _noteFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = Money.parse(_amount.text);
    if (amount == null || amount == 0) return _snack(tr('أدخل مبلغاً صحيحاً'));
    if (_type == TxType.transfer) {
      if (_accountId == null || _toAccountId == null) return _snack(tr('اختر الحسابين'));
      if (_accountId == _toAccountId) return _snack(tr('لا يمكن التحويل لنفس الحساب'));
      if (_isExternal && !(context.read<AppState>().accountById(_toAccountId)?.isLiability ?? false)) {
        return _snack(tr('السداد من مصدر خارجي لحسابات الدين بس (بطاقة ائتمان أو تطبيق تمويل)'));
      }
    } else if (!_isSaving && _category == null) {
      return _snack(tr('اختر الفئة'));
    }
    final s = context.read<AppState>();
    final isTransfer = _type == TxType.transfer;
    // مصدر خارجي يتخزن حساب مصدر فاضي.
    final accountId = _isExternal ? null : _accountId;
    final sms = widget.fromSms;
    if (sms != null) {
      await s.run((r) => r.confirmImport(
            sms.id,
            type: _type,
            amount: amount,
            date: _date,
            accountId: accountId,
            toAccountId: isTransfer ? _toAccountId : null,
            categoryId: isTransfer ? null : _category?.id,
            itemId: isTransfer ? null : _item?.id,
            note: _note.text,
            rememberLast4: _rememberLast4,
          ));
    } else if (_isEdit) {
      await s.run((r) => r.updateTransaction(
            widget.existing!.id,
            type: _type,
            amount: amount,
            date: _date,
            accountId: accountId,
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
            accountId: accountId,
            toAccountId: isTransfer ? _toAccountId : null,
            categoryId: isTransfer ? null : _category?.id,
            itemId: isTransfer ? null : _item?.id,
            note: _note.text,
          ));
    }
    if (!mounted) return;
    final alert = [
      if (_type == TxType.expense) budgetAlertFor(s, _category?.id, _item?.id),
      // مصروف على كارت ائتمان أو تطبيق تمويل: نحذّر لو قرّب من الحد.
      if (_type == TxType.expense)
        if (s.accountById(accountId) case final a?)
          if (s.creditAlert(a) case final c?) tr('تنبيه: {0}', [c.message]),
    ].whereType<String>().join('\n');
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context, true);
    if (alert.isNotEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(alert), backgroundColor: const Color(0xFFB45309)));
    }
  }

  Future<void> _delete() async {
    final ok = await confirmDelete(context);
    if (ok != true || !mounted) return;
    await context.read<AppState>().run((r) => r.deleteTransaction(widget.existing!.id));
    if (mounted) Navigator.pop(context, true);
  }

  /// اختيار حركة سابقة: يملا كل الخانات زيها، والمبلغ لو لسه فاضي.
  void _applyTemplate(TxTemplate t) {
    final s = context.read<AppState>();
    setState(() {
      _type = t.type;
      _category = s.categoryById(t.categoryId);
      _item = _category?.items.where((i) => i.id == t.itemId).firstOrNull;
      if (t.type == TxType.transfer) {
        _accountId = t.accountId ?? AddTransactionScreen.externalSource;
        _toAccountId = s.accountById(t.toAccountId)?.id;
      } else if (s.accountById(t.accountId) != null) {
        _accountId = t.accountId;
      }
      if (_amount.text.trim().isEmpty) _amount.text = _plain(t.amount);
    });
  }

  Widget _noteField(ThemeData theme) {
    final suggest = !_isEdit && !_isSaving && widget.fromSms == null;
    final field = TextField(
      controller: _note,
      focusNode: _noteFocus,
      decoration: InputDecoration(
        labelText: suggest ? tr('الوصف (اكتب أول حرف وهنقترح من اللي قبل كده)') : tr('ملاحظة (اختياري)'),
        prefixIcon: suggest ? const Icon(Icons.manage_search) : null,
        border: const OutlineInputBorder(),
      ),
    );
    if (!suggest) return field;
    final s = context.read<AppState>();
    return RawAutocomplete<TxTemplate>(
      textEditingController: _note,
      focusNode: _noteFocus,
      displayStringForOption: (t) => t.label,
      optionsBuilder: (v) => TxTemplate.match(_templates, v.text),
      onSelected: _applyTemplate,
      fieldViewBuilder: (context, controller, focusNode, onSubmit) => field,
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: AlignmentDirectional.topStart,
        child: Material(
          elevation: 6,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: 320, maxWidth: MediaQuery.sizeOf(context).width - 32),
            child: ListView(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              children: [
                for (final t in options)
                  ListTile(
                    dense: true,
                    leading: Icon(
                      t.type == TxType.transfer
                          ? Icons.swap_horiz
                          : iconFor(s.categoryById(t.categoryId)?.icon),
                      color: s.categoryById(t.categoryId) == null ? null : Color(s.categoryById(t.categoryId)!.color),
                    ),
                    title: Text(t.label),
                    subtitle: t.detail == null || t.detail!.isEmpty ? null : Text(t.detail!),
                    trailing: Text(s.fmt(t.amount), style: theme.textTheme.bodySmall),
                    onTap: () => onSelected(t),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool get _isExternal => _accountId == AddTransactionScreen.externalSource;

  /// يصوّر الإيصال ويملا المبلغ والتاريخ والملاحظة (اسم المحل) باللي اتقرا.
  Future<void> _scanReceipt() async {
    final fromCamera = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: Text(tr('صوّر الإيصال')),
            onTap: () => Navigator.pop(c, true),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(tr('اختار صورة من المعرض')),
            onTap: () => Navigator.pop(c, false),
          ),
        ]),
      ),
    );
    if (fromCamera == null) return;
    try {
      final r = await ReceiptScanner.scan(fromCamera: fromCamera);
      if (r == null || !mounted) return;
      if (r.isEmpty) return _snack(tr('مقدرتش أقرا الإيصال، جرّب صورة أوضح'));
      setState(() {
        if (r.amount != null) _amount.text = _plain(r.amount!);
        if (r.date != null) _date = r.date!;
        if (r.merchant != null && _note.text.trim().isEmpty) _note.text = r.merchant!;
        if (_type != TxType.expense && !_isSaving) {
          _type = TxType.expense;
          _category = null;
          _item = null;
        }
      });
      _snack(r.amount == null ? tr('مالقيتش الإجمالي، اكتبه بإيدك') : tr('اتملت البيانات من الإيصال، راجعها واختار الفئة'));
    } catch (_) {
      _snack(tr('تعذر قراءة الإيصال'));
    }
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Widget _accountPicker(AppState s, String label, int? value, ValueChanged<int?> onChanged, {bool allowExternal = false}) =>
      DropdownButtonFormField<int>(
        key: ValueKey('$label-$allowExternal'),
        initialValue: allowExternal && value == AddTransactionScreen.externalSource
            ? AddTransactionScreen.externalSource
            : s.accountById(value)?.id,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        items: [
          if (allowExternal)
            DropdownMenuItem(
              value: AddTransactionScreen.externalSource,
              child: Row(children: [
                Icon(Icons.output_outlined, size: 18),
                SizedBox(width: 8),
                Text(tr('مصدر خارجي (من برّه التطبيق)')),
              ]),
            ),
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
        title: Text(_isEdit ? tr('تعديل الحركة') : (widget.fromSms != null ? tr('تأكيد عملية من رسالة') : tr('حركة جديدة'))),
        actions: [
          if (!_isEdit && widget.fromSms == null && ReceiptScanner.supported)
            IconButton(tooltip: tr('من صورة الإيصال'), icon: const Icon(Icons.document_scanner_outlined), onPressed: _scanReceipt),
          if (_isEdit) IconButton(tooltip: tr('حذف'), icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.fromSms case final sms?)
            Card(
              margin: const EdgeInsets.only(bottom: 16),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('رسالة من {0}', [sms.bank ?? sms.sender]), style: theme.textTheme.labelLarge),
                    const SizedBox(height: 4),
                    Text(sms.body, style: theme.textTheme.bodySmall),
                    if (sms.last4 != null && sms.accountId == null) ...[
                      const SizedBox(height: 4),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: _rememberLast4,
                        onChanged: (v) => setState(() => _rememberLast4 = v ?? true),
                        title: Text(tr('اربط الكارت المنتهي بـ {0} بالحساب اللي هختاره', [sms.last4])),
                        subtitle: Text(tr('الرسايل الجاية من الكارت ده تتطابق لوحدها')),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (_isSaving)
            Card(child: ListTile(leading: Icon(Icons.savings_outlined), title: Text(tr('إيداع في هدف ادخار'))))
          else
            SegmentedButton<TxType>(
              segments: [
                ButtonSegment(value: TxType.expense, label: Text(tr('مصروف')), icon: Icon(Icons.arrow_upward)),
                ButtonSegment(value: TxType.income, label: Text(tr('دخل')), icon: Icon(Icons.arrow_downward)),
                ButtonSegment(value: TxType.transfer, label: Text(tr('تحويل')), icon: Icon(Icons.swap_horiz)),
              ],
              selected: {_type},
              onSelectionChanged: (v) => setState(() {
                _type = v.first;
                if (_type != TxType.transfer && _isExternal) {
                  _accountId = s.accountById(s.settings.defaultAccountId)?.id ?? s.accounts.firstOrNull?.id;
                }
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
              labelText: tr('المبلغ'),
              suffixText: Currencies.byCode(s.settings.currencyCode).symbol,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          _noteField(theme),
          const SizedBox(height: 16),
          if (_type == TxType.transfer) ...[
            Builder(builder: (context) {
              final toDebt = s.accountById(_toAccountId)?.isLiability ?? false;
              return _accountPicker(s, tr('من حساب'), _accountId, (v) => setState(() => _accountId = v),
                  allowExternal: toDebt || _isExternal);
            }),
            if (_isExternal)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 12, top: 6),
                child: Text(tr('سداد بفلوس من برّه التطبيق: يقلل الدين من غير ما يتحسب دخل ولا مصروف.'),
                    style: theme.textTheme.bodySmall),
              ),
            const SizedBox(height: 12),
            _accountPicker(s, tr('إلى حساب'), _toAccountId, (v) => setState(() => _toAccountId = v)),
            if (s.accounts.length < 2 && !_isExternal)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(tr('أضف حساباً ثانياً من شاشة الحسابات لتتمكن من التحويل.'),
                    style: TextStyle(color: theme.colorScheme.error)),
              ),
          ] else ...[
            if (!_isSaving) ...[
              Text(tr('الفئة'), style: theme.textTheme.labelLarge),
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
                Text(tr('البند'), style: theme.textTheme.labelLarge),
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
              _accountPicker(s, tr('الحساب'), _accountId, (v) => setState(() => _accountId = v)),
          ],
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: Text(DateFormat('EEEE d MMMM yyyy', lc).format(_date)),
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
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check),
            label: Text(_isEdit ? tr('حفظ التعديل') : tr('حفظ')),
          ),
        ],
      ),
    );
  }
}

Future<bool?> confirmDelete(BuildContext context, {String? title}) => showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title ?? tr('حذف الحركة؟')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('حذف'))),
        ],
      ),
    );

/// يفتح شاشة تعديل الحركة.
/// شراء الذهب والفضة بيتعدل من نموذج الأصل نفسه، عشان المبلغ والحساب يفضلوا متطابقين معاه.
Future<void> openTransactionEditor(BuildContext context, TransactionRecord t) async {
  if (!t.isAssetPurchase) {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AddTransactionScreen(existing: t)));
    return;
  }
  final s = context.read<AppState>();
  final asset = (await s.repo.getAssets()).where((a) => a.id == t.assetId).firstOrNull;
  if (!context.mounted) return;
  if (asset != null) {
    await showMetalForm(context, type: asset.type, asset: asset);
  } else if (await confirmDelete(context, title: tr('الأصل ده اتمسح قبل كده. تمسح حركة الشراء وترجّع المبلغ للحساب؟')) == true) {
    await s.run((r) => r.deleteTransaction(t.id));
  }
}

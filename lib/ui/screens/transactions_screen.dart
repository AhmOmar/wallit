import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../widgets/day_card.dart';
import '../widgets/icons.dart';
import '../widgets/period_header.dart';
import '../widgets/transaction_tile.dart';
import 'add_transaction_screen.dart';
import '../../l10n/l10n.dart';

/// الحركات: بدون بحث تعرض الشهر المالي الحالي، ومع البحث أو الفلاتر تبحث في كل الحركات.
class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final _search = TextEditingController();
  TxFilter _filter = const TxFilter();
  List<TransactionRecord>? _results;
  Timer? _debounce;
  AppState? _state;

  @override
  void initState() {
    super.initState();
    _state = context.read<AppState>()..addListener(_onStateChanged);
  }

  @override
  void dispose() {
    _state?.removeListener(_onStateChanged);
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onStateChanged() {
    if (!_filter.isEmpty) _run();
  }

  Future<void> _run() async {
    if (_filter.isEmpty) {
      setState(() => _results = null);
      return;
    }
    final r = await _state!.repo.searchTransactions(_filter);
    if (mounted) setState(() => _results = r);
  }

  void _update(TxFilter f) {
    _filter = f;
    _run();
  }

  TxFilter _copy({String? query, Object? type = _keep, Object? accountId = _keep, Object? categoryId = _keep}) =>
      TxFilter(
        query: query ?? _filter.query,
        type: identical(type, _keep) ? _filter.type : type as TxType?,
        accountId: identical(accountId, _keep) ? _filter.accountId : accountId as int?,
        categoryId: identical(categoryId, _keep) ? _filter.categoryId : categoryId as int?,
      );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final searching = !_filter.isEmpty;
    final list = searching ? (_results ?? const <TransactionRecord>[]) : s.transactions;
    final account = s.accountById(_filter.accountId);
    final category = s.categoryById(_filter.categoryId);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            controller: _search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: tr('ابحث في الحركات: ملاحظة، فئة، بند، حساب'),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _search.clear();
                        _update(_copy(query: ''));
                      },
                    ),
            ),
            onChanged: (v) {
              setState(() {});
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 300), () => _update(_copy(query: v)));
            },
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            children: [
              for (final (t, label) in [
                (TxType.expense, tr('مصروف')),
                (TxType.income, tr('دخل')),
                (TxType.transfer, tr('تحويل')),
                (TxType.saving, tr('ادخار')),
              ])
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: FilterChip(
                    label: Text(label),
                    selected: _filter.type == t,
                    onSelected: (sel) => _update(_copy(type: sel ? t : null)),
                  ),
                ),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: InputChip(
                  avatar: const Icon(Icons.account_balance_wallet_outlined, size: 18),
                  label: Text(account?.name ?? tr('كل الحسابات')),
                  selected: account != null,
                  onPressed: () async {
                    final id = await _pick<int>(context, tr('الحساب'), [
                      for (final a in s.accounts) (a.id, a.name, iconFor(a.icon), Color(a.color)),
                    ]);
                    if (id != null) _update(_copy(accountId: id == -1 ? null : id));
                  },
                ),
              ),
              InputChip(
                avatar: const Icon(Icons.category_outlined, size: 18),
                label: Text(category?.name ?? tr('كل الفئات')),
                selected: category != null,
                onPressed: () async {
                  final id = await _pick<int>(context, tr('الفئة'), [
                    for (final c in s.categories) (c.id, c.name, iconFor(c.icon), Color(c.color)),
                  ]);
                  if (id != null) _update(_copy(categoryId: id == -1 ? null : id));
                },
              ),
            ],
          ),
        ),
        if (searching)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: Row(
              children: [
                Expanded(child: Text(tr('{0} نتيجة في كل الفترات', [list.length]))),
                TextButton(
                  onPressed: () {
                    _search.clear();
                    _update(const TxFilter());
                  },
                  child: Text(tr('مسح الفلاتر')),
                ),
              ],
            ),
          )
        else
          const PeriodHeader(),
        const Divider(height: 1),
        Expanded(
          child: list.isEmpty
              ? Center(child: Text(searching ? tr('لا توجد نتائج') : tr('لا توجد حركات في هذا الشهر')))
              : Builder(
                  builder: (context) {
                    final days = groupByDay(list);
                    return ListView.builder(
                      padding: const EdgeInsets.only(top: 6, bottom: 96),
                      itemCount: days.length,
                      itemBuilder: (context, i) {
                        final day = days[i];
                        return DayCard(
                          date: day.first.date,
                          txs: day,
                          children: [
                            for (final t in day)
                              TransactionTile(
                                t,
                                showDate: false,
                                onTap: () => openTransactionEditor(context, t),
                                onDelete: () async {
                                  if (await confirmDelete(context) == true) {
                                    await s.run((r) => r.deleteTransaction(t.id));
                                  }
                                },
                              ),
                          ],
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}

const _keep = Object();

/// قائمة اختيار بسيطة. ترجع -1 لاختيار "الكل".
Future<T?> _pick<T>(BuildContext context, String title, List<(T, String, IconData, Color)> options) =>
    showModalBottomSheet<T>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.7),
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(title: Text(title, style: Theme.of(c).textTheme.titleMedium)),
              ListTile(
                leading: const Icon(Icons.select_all),
                title: Text(tr('الكل')),
                onTap: () => Navigator.pop(c, -1 as T),
              ),
              for (final (v, name, icon, color) in options)
                ListTile(
                  leading: Icon(icon, color: color),
                  title: Text(name),
                  onTap: () => Navigator.pop(c, v),
                ),
            ],
          ),
        ),
      ),
    );

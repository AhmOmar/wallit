import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/look.dart';
import '../../core/period.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../look_theme.dart';
import '../widgets/day_card.dart';
import '../widgets/icons.dart';
import '../widgets/motion.dart';
import '../widgets/period_header.dart';
import '../widgets/transaction_tile.dart';
import 'add_transaction_screen.dart';
import '../../l10n/l10n.dart';

/// مدى العرض. الأسبوع آخر 7 أيام، والشهر هو الشهر المالي.
enum _Range { day, week, month, year }

/// الحركات: بدون بحث تعرض اليوم أو الأسبوع أو الشهر المالي أو السنة، ومع البحث أو الفلاتر تبحث في كل الحركات.
class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key, this.categoryId});

  /// لو موجود، تتعرض حركات الفئة دي بس في الفترة.
  final int? categoryId;

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final _search = TextEditingController();
  TxFilter _filter = const TxFilter();
  List<TransactionRecord>? _results;
  Timer? _debounce;
  AppState? _state;
  bool _showSearch = false;
  late int? _categoryId = widget.categoryId;
  _Range _range = _Range.month;

  /// آخر يوم في مدى اليوم والأسبوع، وسنة العرض.
  DateTime _anchor = DateUtils.dateOnly(DateTime.now());

  /// حركات المدى المختار غير الشهر (الشهر جاهز في [AppState]). null لسه بتتحمّل.
  List<TransactionRecord>? _ranged;
  int _load = 0;
  DateTime _shownAt = DateTime.now();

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
    if (_range != _Range.month) _loadRange();
  }

  FinancialPeriod get _span => switch (_range) {
        _Range.day => FinancialPeriod(_anchor, _anchor),
        _Range.week => FinancialPeriod(DateTime(_anchor.year, _anchor.month, _anchor.day - 6), _anchor),
        _Range.month => _state!.period,
        _Range.year => FinancialPeriod(_yearPeriods.first.start, _yearPeriods.last.end),
      };

  /// الشهور المالية اللي اسمها في السنة المختارة.
  List<FinancialPeriod> get _yearPeriods =>
      _state!.availablePeriods.where((p) => p.nameMonth.year == _anchor.year).toList();

  Future<void> _loadRange() async {
    final n = ++_load;
    final r = await _state!.repo.getTransactions(_span);
    // لو المستخدم غيّر المدى قبل ما ده يخلص، نتجاهله.
    if (mounted && n == _load) setState(() => _ranged = r);
  }

  void _setRange(_Range r, [DateTime? anchor]) {
    setState(() {
      _range = r;
      if (anchor != null) _anchor = anchor;
      if (r == _Range.year && _yearPeriods.isEmpty) _anchor = _state!.availablePeriods.last.nameMonth;
      _ranged = null;
      _shownAt = DateTime.now();
    });
    if (r != _Range.month) _loadRange();
  }

  /// المدى السابق أو اللي بعده، أو null لو بره الفترات المتاحة.
  DateTime? _step(int dir) {
    final all = _state!.availablePeriods;
    if (_range == _Range.year) {
      final y = _anchor.year + dir;
      return all.any((p) => p.nameMonth.year == y) ? DateTime(y) : null;
    }
    final d = DateTime(_anchor.year, _anchor.month, _anchor.day + dir * (_range == _Range.week ? 7 : 1));
    final first = _range == _Range.week ? DateTime(d.year, d.month, d.day - 6) : d;
    return d.isBefore(all.first.start) || first.isAfter(all.last.end) ? null : d;
  }

  Future<void> _delete(TransactionRecord t) async {
    final s = _state!;
    if (!s.ensurePremium()) return;
    final messenger = ScaffoldMessenger.of(context);
    final deleted = await s.run((r) => r.deleteForUndo(t.id));
    if (deleted == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(t.assetId == null ? tr('الحركة اتمسحت') : tr('المبلغ رجع للحساب، والذهب أو الفضة لسه في الأصول')),
        persist: false,
        duration: const Duration(seconds: 6),
        action: SnackBarAction(label: tr('تراجع'), onPressed: () => s.run((r) => r.restoreTransaction(deleted))),
      ));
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
    final inRange = _range == _Range.month ? (s.loading ? null : s.transactions) : _ranged;
    final list = searching
        ? _results
        : _categoryId == null
            ? inRange
            : inRange?.where((t) => t.categoryId == _categoryId).toList();
    final scoped = s.categoryById(_categoryId);
    final account = s.accountById(_filter.accountId);
    final category = s.categoryById(_filter.categoryId);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 10, 8, 2),
          child: Row(
            children: [
              Expanded(
                child: Text(tr('سجل الحركات'),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              ),
              IconButton(
                tooltip: _showSearch ? tr('إغلاق البحث') : tr('بحث وفلترة'),
                icon: Icon(_showSearch ? Icons.close : Icons.search),
                onPressed: () {
                  setState(() => _showSearch = !_showSearch);
                  if (!_showSearch) {
                    _debounce?.cancel();
                    _search.clear();
                    _update(const TxFilter());
                  }
                },
              ),
            ],
          ),
        ),
        if (_showSearch) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: TextField(
            autofocus: true,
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
        ],
        if (searching)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: Row(
              children: [
                Expanded(child: Text(tr('{0} نتيجة في كل الفترات', [list?.length ?? 0]))),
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
        else ...[
          _RangePicker(value: _range, onChanged: _setRange),
          if (_range == _Range.month) const PeriodHeader() else _rangeHeader(context),
          if (scoped != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: InputChip(
                  avatar: Icon(iconFor(scoped.icon), size: 18, color: Color(scoped.color)),
                  label: Text(scoped.name),
                  onDeleted: () => setState(() => _categoryId = null),
                  deleteButtonTooltipMessage: tr('مسح الفلاتر'),
                ),
              ),
            ),
          if (list != null) _Totals(list),
        ],
        Expanded(
          child: list == null
              ? const SkeletonList()
              : list.isEmpty
                  ? Center(
                      child: Text(searching
                          ? tr('لا توجد نتائج')
                          : _range == _Range.month
                              ? tr('لا توجد حركات في هذا الشهر')
                              : tr('لا توجد حركات في المدة دي')))
                  : !searching && _range == _Range.year
                      ? _yearList(list)
                      : _dayList(list),
        ),
      ],
    );
  }

  Widget _rangeHeader(BuildContext context) {
    final span = _span;
    final f = DateFormat('d MMMM', lc);
    final label = switch (_range) {
      _Range.day => DateFormat(tr('EEEE، d MMMM yyyy'), lc).format(_anchor),
      _Range.year => DateFormat('yyyy', lc).format(DateTime(_anchor.year)),
      _ => tr('من {0} إلى {1}', [f.format(span.start), f.format(span.end)]),
    };
    Widget arrow(String tip, IconData icon, int dir) {
      final to = _step(dir);
      return IconButton(tooltip: tip, icon: Icon(icon), onPressed: to == null ? null : () => _setRange(_range, to));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          arrow(tr('السابق'), Icons.chevron_left, -1),
          Expanded(
            child: Text(label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
          ),
          arrow(tr('التالي'), Icons.chevron_right, 1),
        ],
      ),
    );
  }

  Widget _yearList(List<TransactionRecord> list) {
    final s = _state!;
    final theme = Theme.of(context);
    final look = LookTheme.of(context);
    final months = [
      for (final p in _yearPeriods.reversed)
        (p, list.where((t) => p.contains(t.date)).toList()),
    ].where((m) => m.$2.isNotEmpty).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
      children: [
        for (final (i, (p, txs)) in months.indexed)
          Rise(
            index: i,
            enabled: _fresh,
            child: Card(
              margin: const EdgeInsets.only(bottom: 8),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                title: Text(periodName(p), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(tr('{0} حركة', [txs.length])),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(s.fmt(_sum(txs, TxType.income), sign: '+'),
                        style: theme.textTheme.labelLarge?.copyWith(color: look.positive)),
                    Text(s.fmt(-_sum(txs, TxType.expense)),
                        style: theme.textTheme.labelLarge?.copyWith(color: look.negative)),
                  ],
                ),
                onTap: () async {
                  await s.goToPeriod(p);
                  if (mounted) _setRange(_Range.month);
                },
              ),
            ),
          ),
      ],
    );
  }

  /// حركة الدخول بتشتغل أول ما المدى يتفتح بس، مش مع كل نزول وطلوع في القائمة.
  bool get _fresh => DateTime.now().difference(_shownAt) < const Duration(milliseconds: 900);

  Widget _dayList(List<TransactionRecord> list) {
    final days = groupByDay(list);
    final each = LookTheme.of(context).look.tx == LookTx.each;
    // الرأس الثابت ارتفاعه بيكبر مع حجم الخط بتاع الموبايل.
    final scaler = MediaQuery.textScalerOf(context);
    final header = 20 + (scaler.scale(14) + scaler.scale(12)) * 1.6;
    Widget row(TransactionRecord t, {double radius = 20}) => SwipeActions(
          key: ValueKey(t.id),
          radius: radius,
          onEdit: () => openTransactionEditor(context, t),
          onDelete: () => _delete(t),
          child: TransactionTile(
            t,
            showDate: false,
            onTap: () => openTransactionEditor(context, t),
            onDelete: () async {
              if (await confirmDelete(context) == true) await _delete(t);
            },
          ),
        );
    var n = 0;
    return CustomScrollView(
      key: ValueKey((_range, _span.start)),
      slivers: [
        const SliverToBoxAdapter(child: SizedBox(height: 4)),
        if (each)
          for (final day in days)
            () {
              final base = n;
              n += day.length;
              return SliverMainAxisGroup(
                slivers: [
                  PinnedHeaderSliver(
                    child: SizedBox(
                      height: header,
                      child: Center(child: DayHeader(date: day.first.date, txs: day)),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    sliver: SliverList.builder(
                      itemCount: day.length,
                      itemBuilder: (_, i) => Rise(
                        index: base + i,
                        enabled: _fresh,
                        child: FadeUnder(
                          header: header,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Card(
                              margin: EdgeInsets.zero,
                              clipBehavior: Clip.antiAlias,
                              child: row(day[i]),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }()
        else
          SliverList.builder(
            itemCount: days.length,
            itemBuilder: (_, i) => Rise(
              index: i,
              enabled: _fresh,
              child: DayCard(date: days[i].first.date, txs: days[i], children: [for (final t in days[i]) row(t, radius: 0)]),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
}

int _sum(List<TransactionRecord> list, TxType type) =>
    list.where((t) => t.type == type).fold(0, (a, t) => a + t.amount);

/// يوم / أسبوع / شهر / سنة، والاختيار بيتزحلق.
class _RangePicker extends StatelessWidget {
  const _RangePicker({required this.value, required this.onChanged});
  final _Range value;
  final void Function(_Range) onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final look = LookTheme.of(context);
    final labels = [tr('يوم'), tr('أسبوع'), tr('شهر'), tr('سنة')];
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 2),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              alignment: AlignmentDirectional(-1 + value.index * 2 / 3, 0),
              child: FractionallySizedBox(
                widthFactor: 0.25,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: look.palette.hero, borderRadius: BorderRadius.circular(20)),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final r in _Range.values)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: r == value,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: r == value ? null : () => onChanged(r),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text(
                          labels[r.index],
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: r == value ? Colors.white : scheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals(this.list);
  final List<TransactionRecord> list;

  @override
  Widget build(BuildContext context) {
    final look = LookTheme.of(context);
    Widget box(String label, int v, Color color) => Expanded(
          child: Card(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: Theme.of(context).textTheme.labelMedium),
                  const SizedBox(height: 2),
                  MoneyText(v, size: 17, color: color),
                ],
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
      child: Row(children: [
        box(tr('الدخل'), _sum(list, TxType.income), look.positive),
        box(tr('المصروف'), _sum(list, TxType.expense), look.negative),
        box(tr('التحويلات'), _sum(list, TxType.transfer), look.accent),
      ]),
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

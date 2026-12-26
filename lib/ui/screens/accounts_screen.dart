import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../look_theme.dart';
import '../widgets/amount_badge.dart';
import '../widgets/icon_picker.dart';
import '../widgets/icons.dart';
import '../widgets/day_card.dart';
import '../widgets/transaction_tile.dart';
import 'add_transaction_screen.dart';
import 'debt_panel.dart';
import '../../l10n/l10n.dart';

/// قائمة كل الحسابات بأرصدتها، والضغط على حساب يفتح حركاته.
class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final scheme = Theme.of(context).colorScheme;
    final look = LookTheme.of(context);
    final ink = look.softInk(look.palette.hero).withValues(alpha: 0.85);
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 10, 8, 0),
          child: Row(
            children: [
              Expanded(child: Text(tr('حساباتي'),
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800))),
              IconButton(
                tooltip: tr('تحويل بين حسابات'),
                icon: const Icon(Icons.swap_horiz),
                onPressed: () {
                  if (!s.ensurePremium()) return;
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AddTransactionScreen(initialType: TxType.transfer)),
                  );
                },
              ),
              IconButton(
                tooltip: tr('إضافة حساب'),
                icon: const Icon(Icons.add_card),
                onPressed: () => showAccountForm(context),
              ),
            ],
          ),
        ),
        Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: look.softCard(look.palette.hero),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: look.softBorder(look.palette.hero)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('إجمالي الأرصدة'), style: TextStyle(color: ink)),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: AmountBadge(
                  s.fmt(s.totalBalance),
                  s.totalBalance,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              Text(tr('{0} حساب', [s.accounts.length]), style: TextStyle(color: ink)),
              if (s.totalOwed > 0)
                Text(tr('منها مستحق على البطاقات وتطبيقات التمويل: {0}', [s.fmt(s.totalOwed)]),
                    style: TextStyle(color: ink)),
            ],
          ),
        ),
        for (final a in s.accounts)
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: ListTile(
              leading: IconBadge(icon: iconFor(a.icon), color: Color(a.color)),
              title: Text(a.name),
              subtitle: Text([
                accountTypeNames[a.type] ?? a.type,
                if (a.isLiability) ?_availableText(s, a),
              ].join(' • ')),
              trailing: _BalanceText(a, s.balanceOf(a.id), errorColor: scheme.error),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AccountDetailScreen(a.id))),
            ),
          ),
        if (s.accounts.isEmpty)
          Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: Text(tr('لا توجد حسابات. أضف حسابك الأول.'))),
          ),
      ],
    );
  }
}

/// "متاح X" تحت حساب الدين لو له حد ائتماني.
String? _availableText(AppState s, Account a) {
  final avail = s.creditOf(a).available;
  if (avail == null) return null;
  return avail < 0 ? tr('متجاوز الحد') : tr('متاح {0}', [s.fmt(avail)]);
}

/// رصيد الحساب في القائمة. حساب التمويل يُعرض كمبلغ مستحق (موجب) بدل رصيد سالب.
class _BalanceText extends StatelessWidget {
  const _BalanceText(this.account, this.balance, {required this.errorColor});
  final Account account;
  final int balance;
  final Color errorColor;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final style = TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: balance < 0 ? errorColor : (balance > 0 ? LookTheme.of(context).positive : null));
    if (!account.isLiability || balance > 0) return Text(s.fmt(balance), style: style);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(s.fmt(-balance), style: style),
        Text(tr('مستحق'), style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

enum _Filter { all, income, expense, transfer }

/// تفاصيل حساب: رصيده وكل حركاته (دخل، مصروف، تحويل وارد وصادر) مع رصيد جارٍ بعد كل حركة.
class AccountDetailScreen extends StatefulWidget {
  const AccountDetailScreen(this.accountId, {super.key});
  final int accountId;

  @override
  State<AccountDetailScreen> createState() => _AccountDetailScreenState();
}

class _AccountDetailScreenState extends State<AccountDetailScreen> {
  List<TransactionRecord>? _txs;
  _Filter _filter = _Filter.all;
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
    final txs = await _state!.repo.getAccountTransactions(widget.accountId);
    if (mounted) setState(() => _txs = txs);
  }

  bool _matches(TransactionRecord t) => switch (_filter) {
    _Filter.all => true,
    _Filter.income => t.type == TxType.income,
    _Filter.expense => t.type == TxType.expense || t.type == TxType.saving,
    _Filter.transfer => t.type == TxType.transfer,
  };

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final account = s.accountById(widget.accountId);
    if (account == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(tr('الحساب غير موجود'))),
      );
    }
    final txs = _txs;
    final balance = s.balanceOf(account.id);

    // الرصيد الجاري: نبدأ من الرصيد الحالي ونرجع للخلف (القائمة مرتبة الأحدث أولاً).
    final running = <int, int>{};
    if (txs != null) {
      var b = balance;
      for (final t in txs) {
        running[t.id] = b;
        b -= t.effectOn(account.id);
      }
    }
    int sumOf(bool Function(int effect) test) =>
        (txs ?? const <TransactionRecord>[]).map((t) => t.effectOn(account.id)).where(test).fold(0, (a, b) => a + b);
    final totalIn = sumOf((e) => e > 0);
    final totalOut = -sumOf((e) => e < 0);
    final visible = (txs ?? const <TransactionRecord>[]).where(_matches).toList();
    final color = Color(account.color);

    return Scaffold(
      appBar: AppBar(
        title: Text(account.name),
        actions: [
          IconButton(
            tooltip: tr('تعديل الحساب'),
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => showAccountForm(context, account: account),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          if (!s.ensurePremium()) return;
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => AddTransactionScreen(initialAccountId: account.id)),
          );
        },
        icon: const Icon(Icons.add),
        label: Text(tr('حركة جديدة')),
      ),
      body: txs == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                Card(
                  margin: const EdgeInsets.all(12),
                  color: color.withValues(alpha: 0.12),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(iconFor(account.icon), color: color),
                            const SizedBox(width: 8),
                            Text(accountTypeNames[account.type] ?? account.type),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(account.isLiability && balance <= 0 ? tr('المبلغ المستحق عليك') : tr('الرصيد الحالي'),
                            style: Theme.of(context).textTheme.labelMedium),
                        Text(
                          s.fmt(account.isLiability && balance <= 0 ? -balance : balance),
                          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: account.isLiability && balance <= 0
                                  ? LookTheme.of(context).amount(-balance)
                                  : LookTheme.of(context).amount(balance, balance > 0 ? LookTheme.of(context).positive : null)),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(child: _MiniStat(tr('وارد'), s.fmt(totalIn), LookTheme.of(context).positive)),
                            Expanded(child: _MiniStat(tr('صادر'), s.fmt(totalOut), Theme.of(context).colorScheme.error)),
                            Expanded(child: _MiniStat(tr('رصيد افتتاحي'), s.fmt(account.openingBalance), LookTheme.of(context).amount(account.openingBalance, account.openingBalance > 0 ? LookTheme.of(context).positive : null))),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (account.isLiability) DebtPanel(account),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      for (final f in _Filter.values)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: ChoiceChip(
                            label: Text(switch (f) {
                              _Filter.all => tr('الكل ({0})', [txs.length]),
                              _Filter.income => tr('دخل'),
                              _Filter.expense => tr('مصروف'),
                              _Filter.transfer => tr('تحويلات'),
                            }),
                            selected: _filter == f,
                            onSelected: (_) => setState(() => _filter = f),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                if (visible.isEmpty)
                  Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: Text(tr('لا توجد حركات'))),
                  ),
                for (final day in groupByDay(visible))
                  DayCard(
                    date: day.first.date,
                    accountId: account.id,
                    txs: day,
                    children: [
                      for (final t in day)
                        TransactionTile(
                          t,
                          accountId: account.id,
                          runningBalance: running[t.id],
                          showDate: false,
                          onTap: () => openTransactionEditor(context, t),
                        ),
                    ],
                  ),
              ],
            ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.label, this.value, this.color);
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.labelSmall),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          value,
          style: TextStyle(fontWeight: FontWeight.bold, color: color),
        ),
      ),
    ],
  );
}

/// نموذج إضافة أو تعديل حساب.
Future<void> showAccountForm(BuildContext context, {Account? account}) async {
  if (!context.read<AppState>().ensurePremium()) return;
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _AccountForm(account),
  );
}

class _AccountForm extends StatefulWidget {
  const _AccountForm(this.account);
  final Account? account;

  @override
  State<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<_AccountForm> {
  late final _name = TextEditingController(text: widget.account?.name ?? '');
  // حساب التمويل يُكتب رصيده الافتتاحي كمبلغ مستحق موجب، ويُخزَّن بالسالب.
  late final _opening = TextEditingController(
    text: widget.account == null
        ? ''
        : _plain(widget.account!.isLiability ? -widget.account!.openingBalance : widget.account!.openingBalance),
  );
  late final _limit = TextEditingController(
    text: widget.account?.creditLimit == null ? '' : _plain(widget.account!.creditLimit!),
  );
  late final _last4 = TextEditingController(text: widget.account?.cardLast4.join(', ') ?? '');
  late String _type = widget.account?.type ?? 'bank';
  late String _icon = widget.account?.icon ?? accountTypeIcons['bank']!;
  late int _color = widget.account?.color ?? paletteColors[6];

  static String _plain(int minor) {
    final v = Money.fromMinor(minor);
    return v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
  }

  @override
  void dispose() {
    _name.dispose();
    _opening.dispose();
    _limit.dispose();
    _last4.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final opening = _opening.text.trim().isEmpty ? 0 : Money.parse(_opening.text.replaceAll('-', ''));
    if (opening == null) return;
    final entered = _opening.text.trim().startsWith('-') ? -opening : opening;
    final signed = Account.isLiabilityType(_type) ? -entered : entered;
    final limit = _limit.text.trim().isEmpty ? null : Money.parse(_limit.text);
    final s = context.read<AppState>();
    final a = widget.account;
    if (a == null) {
      await s.run((r) =>
          r.addAccount(name, _type,
              openingBalance: signed, icon: _icon, color: _color, creditLimit: limit, cardLast4: _last4.text));
    } else {
      await s.run(
        (r) => r.updateAccount(a.id,
            name: name,
            type: _type,
            openingBalance: signed,
            icon: _icon,
            color: _color,
            creditLimit: limit,
            cardLast4: _last4.text),
      );
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _archive() async {
    final nav = Navigator.of(context);
    final ok = await confirmDelete(context, title: tr('إخفاء الحساب؟ ستبقى حركاته محفوظة.'));
    if (ok != true || !mounted) return;
    await context.read<AppState>().run((r) => r.archiveAccount(widget.account!.id));
    nav.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.account == null ? tr('حساب جديد') : tr('تعديل الحساب'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              autofocus: widget.account == null,
              decoration: InputDecoration(labelText: tr('اسم الحساب'), border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: InputDecoration(labelText: tr('النوع'), border: OutlineInputBorder()),
              items: [for (final e in accountTypeNames.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() {
                // نغيّر الأيقونة مع النوع ما دام المستخدم لم يختر أيقونة بنفسه.
                if (_icon == accountTypeIcons[_type]) _icon = accountTypeIcons[v] ?? _icon;
                _type = v!;
              }),
            ),
            if (accountTypeHints[_type] case final hint?)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 12, top: 6),
                child: Text(hint, style: Theme.of(context).textTheme.bodySmall),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _opening,
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              decoration: InputDecoration(
                labelText: switch (_type) {
                  'financing' || 'card' => tr('المبلغ المستحق عليك حالياً'),
                  'investment' => tr('القيمة الحالية للاستثمار'),
                  _ => tr('الرصيد الافتتاحي'),
                },
                helperText: switch (_type) {
                  'financing' || 'card' =>
                    tr('اكتبه موجباً. المشتريات مصروف من الحساب ده، والسداد من زر "سداد" في صفحة الحساب (من حساب تاني أو من مصدر خارجي).'),
                  'investment' => tr('المبلغ المستثمر أو قيمة المحفظة اليوم. الإيداع والسحب سجّلهما تحويلاً.'),
                  _ => tr('الرصيد قبل تسجيل أي حركة. استخدم - للديون مثل البطاقة الائتمانية.'),
                },
                helperMaxLines: 3,
                border: const OutlineInputBorder(),
              ),
            ),
            if (Account.isLiabilityType(_type)) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _limit,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: tr('الحد الائتماني (اختياري)'),
                  helperText: tr('عشان نوريك المتاح ونحذرك لما تقرب منه'),
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            if (_type != 'cash' && _type != 'investment') ...[
              const SizedBox(height: 12),
              TextField(
                controller: _last4,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: tr('آخر 4 أرقام من الكارت (اختياري)'),
                  helperText: tr('لسحب العمليات من رسايل البنك. أكتر من كارت؟ افصل بينهم بفاصلة'),
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: IconBadge(icon: iconFor(_icon), color: Color(_color)),
              title: Text(tr('الأيقونة واللون')),
              subtitle: Text(tr('اضغط للاختيار من أكثر من 300 أيقونة')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final r = await showIconPicker(context, icon: _icon, color: _color);
                if (r != null) {
                  setState(() {
                    _icon = r.icon;
                    _color = r.color;
                  });
                }
              },
            ),
            const SizedBox(height: 20),
            FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check), label: Text(tr('حفظ'))),
            if (widget.account != null) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _archive,
                icon: const Icon(Icons.archive_outlined),
                label: Text(tr('إخفاء الحساب')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

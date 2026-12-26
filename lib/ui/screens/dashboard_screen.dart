import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../platform/web_support.dart';
import '../../state/app_state.dart';
import '../look_theme.dart';
import '../theme.dart';
import '../widgets/icon_picker.dart';
import '../widgets/amount_text.dart';
import '../widgets/icons.dart';
import '../widgets/period_header.dart';
import '../widgets/motion.dart';
import 'accounts_screen.dart';
import 'add_transaction_screen.dart';
import 'bills_screen.dart';
import 'budgets_screen.dart';
import 'home_shell.dart';
import 'more_screen.dart';
import 'sms_imports_screen.dart';
import '../../l10n/l10n.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final sum = s.summary;
    if (s.loading || sum == null) return const SkeletonList();
    final overdue = s.overdue;
    final theme = Theme.of(context);
    final look = LookTheme.of(context);
    void push(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

    return RefreshIndicator(
      onRefresh: s.refresh,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 10, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_greeting(), style: theme.textTheme.titleSmall),
                      Text('Walletak',
                          style: theme.textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w800, color: theme.colorScheme.primary)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: tr('الفواتير'),
                  icon: Badge(
                    isLabelVisible: overdue.isNotEmpty,
                    label: Text('${overdue.length}'),
                    child: const Icon(Icons.notifications_outlined),
                  ),
                  onPressed: () => push(const BillsScreen()),
                ),
                IconButton(
                  tooltip: tr('المزيد'),
                  icon: const Icon(Icons.settings_outlined),
                  onPressed: () => push(const MoreScreen()),
                ),
              ],
            ),
          ),
          if (shouldOfferIosInstall)
            Card(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: ListTile(
                leading: IconBadge(icon: Icons.ios_share, color: look.accent),
                title: Text(tr('ثبّت Walletak على الآيفون')),
                subtitle: Text(tr('من Safari اضغط مشاركة، وبعدها "إضافة إلى الشاشة الرئيسية". ثبّته قبل ما تسجل بياناتك، لأن التطبيق المثبت بيبدأ ببيانات منفصلة عن المتصفح.')),
              ),
            ),
          _HeroCard(sum: sum),
          if (overdue.isNotEmpty)
            Card(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              color: AppColors.expense.withValues(alpha: 0.1),
              child: ListTile(
                leading: const IconBadge(icon: Icons.warning_amber_rounded, color: AppColors.expense),
                title: Text(tr('لديك {0} فاتورة متأخرة عن السداد', [overdue.length])),
                subtitle: Text(overdue.map((r) => r.billName).join(tr('، '))),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => push(const BillsScreen()),
              ),
            ),
          for (final alert in s.alerts)
            Card(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              color: (alert.severe ? AppColors.expense : const Color(0xFFF59E0B)).withValues(alpha: 0.1),
              child: ListTile(
                leading: IconBadge(
                  icon: alert.accountId != null ? Icons.credit_card : Icons.donut_large,
                  color: alert.severe ? AppColors.expense : const Color(0xFFF59E0B),
                ),
                title: Text(alert.message),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => alert.accountId != null
                    ? push(AccountDetailScreen(alert.accountId!))
                    : HomeShellState.open(context, HomeShellState.budgets),
              ),
            ),
          if (s.pendingImports > 0)
            Card(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: ListTile(
                leading: const IconBadge(icon: Icons.sms_outlined, color: Color(0xFF14B8A6)),
                title: Text(tr('{0} عملية من رسايل البنك مستنية تأكيدك', [s.pendingImports])),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => push(const SmsImportsScreen()),
              ),
            ),
          _SectionTitle(tr('حساباتي')),
          SizedBox(
            height: 52 + MediaQuery.textScalerOf(context).scale(66),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final a in s.accounts) _AccountCard(a, s.balanceOf(a.id)),
                _AddAccountCard(),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const PeriodHeader(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                _StatCard(tr('ادخار'), s.fmt(sum.saving), AppColors.saving, Icons.savings_outlined),
                _StatCard(tr('المتبقي'), s.fmt(sum.net), look.amount(sum.net, look.accent)!, Icons.account_balance_wallet_outlined),
              ],
            ),
          ),
          if (s.recentMonths.length > 1 && s.recentMonths.any((m) => m.expense > 0)) const _MonthsCard(),
          if (sum.income > 0) _SpendMeter(spent: sum.expense + sum.saving, income: sum.income),
          if (s.openReminders.isNotEmpty) const _UpcomingBills(),
          const BudgetsSummaryCard(),
          if (sum.expenseByCategory.isNotEmpty) ...[
            _SectionTitle(tr('توزيع المصروفات')),
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    SizedBox(
                      height: 180,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          PieChart(
                            PieChartData(
                              sectionsSpace: 3,
                              centerSpaceRadius: 58,
                              sections: [
                                for (final c in sum.expenseByCategory)
                                  PieChartSectionData(
                                    value: c.total.toDouble(),
                                    color: Color(c.color),
                                    radius: 26,
                                    showTitle: false,
                                  ),
                              ],
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(tr('المصروف'), style: theme.textTheme.labelMedium),
                              Text(s.fmt(sum.expense),
                                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final c in sum.expenseByCategory)
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () =>
                            HomeShellState.open(context, HomeShellState.transactions, categoryId: c.categoryId),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              IconBadge(icon: iconFor(c.icon), color: Color(c.color), size: 36),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(children: [
                                      Expanded(
                                        child: Text.rich(TextSpan(text: c.name, children: [
                                          TextSpan(
                                            text: '  ${tr('{0} حركة', [c.count])}',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                                          ),
                                        ])),
                                      ),
                                      Text(s.fmt(c.total), style: const TextStyle(fontWeight: FontWeight.w600)),
                                    ]),
                                    const SizedBox(height: 6),
                                    GrowBar(ratio: sum.expense == 0 ? 0 : c.total / sum.expense, color: Color(c.color)),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right, size: 20),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          _SectionTitle(
            tr('آخر الحركات'),
            onAll: s.transactions.isEmpty ? null : () => HomeShellState.open(context, HomeShellState.transactions),
          ),
          if (s.transactions.isEmpty)
            Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                  child: Text(tr('لا توجد حركات في هذا الشهر بعد.\nاضغط + للبدء.'), textAlign: TextAlign.center)),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, t) in s.transactions.take(6).indexed) Rise(index: i, child: _RecentCard(t)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  static String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return tr('صباح الخير');
    if (h < 18) return tr('نهارك سعيد');
    return tr('مساء الخير');
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.sum});
  final PeriodSummary sum;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final t = Theme.of(context).textTheme;
    final look = LookTheme.of(context);
    final c = look.palette.hero;
    final ink = look.softInk(c);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: look.softCard(c),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: look.softBorder(c)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('صافي الثروة'), style: t.labelLarge?.copyWith(color: ink.withValues(alpha: 0.85))),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: AmountText(s.fmt(s.netWorth), s.netWorth,
                style: t.headlineLarge?.copyWith(fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 6),
          Text(tr('في الحسابات: {0}', [s.fmt(s.totalBalance)]), style: t.bodySmall?.copyWith(color: ink.withValues(alpha: 0.85))),
          if (s.totalOwed > 0)
            Text(tr('مستحق لتطبيقات التمويل: {0}', [s.fmt(s.totalOwed)]),
                style: t.bodySmall?.copyWith(color: ink.withValues(alpha: 0.85))),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(child: _HeroStat(tr('دخل الشهر'), s.fmt(sum.income), Icons.south_west, look.positive)),
              const SizedBox(width: 12),
              Expanded(child: _HeroStat(tr('مصروف الشهر'), s.fmt(sum.expense), Icons.north_east, look.negative)),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat(this.label, this.value, this.icon, this.color);
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final look = LookTheme.of(context);
    final ink = look.softInk(look.palette.hero);
    return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: look.dark ? 0.08 : 0.4),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            CircleAvatar(radius: 16, backgroundColor: color.withValues(alpha: 0.14), child: Icon(icon, size: 18, color: color)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(color: ink.withValues(alpha: 0.85), fontSize: 12)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(value, style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard(this.a, this.balance);
  final Account a;
  final int balance;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final c = Color(a.color);
    final look = LookTheme.of(context);
    final ink = look.softInk(c);
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AccountDetailScreen(a.id))),
        child: Container(
          width: 170,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: look.softCard(c),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: look.softBorder(c)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(iconFor(a.icon), color: ink, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(a.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: ink, fontWeight: FontWeight.w600)),
                ),
              ]),
              const Spacer(),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: AmountText(s.fmt(balance), balance,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              ),
              Text(accountTypeNames[a.type] ?? '', style: TextStyle(color: ink.withValues(alpha: 0.85), fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddAccountCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () => showAccountForm(context),
      child: Container(
        width: 110,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: scheme.outlineVariant, width: 1.5),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_card, color: scheme.primary),
            const SizedBox(height: 6),
            Text(tr('حساب جديد'), style: TextStyle(color: scheme.primary)),
          ],
        ),
      ),
    );
  }
}

class _SpendMeter extends StatelessWidget {
  const _SpendMeter({required this.spent, required this.income});
  final int spent;
  final int income;

  @override
  Widget build(BuildContext context) {
    final ratio = (spent / income).clamp(0.0, 1.0);
    final over = spent > income;
    final look = LookTheme.of(context);
    final color = over ? look.negative : (ratio > 0.8 ? look.warning : look.positive);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(tr('صرفت من دخلك'), style: TextStyle(fontWeight: FontWeight.w600))),
              Text('${(spent * 100 / income).round()}%', style: TextStyle(color: color, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 10),
            GrowBar(ratio: ratio, color: color, height: 10),
            if (over) ...[
              const SizedBox(height: 8),
              Text(tr('مصروفاتك تجاوزت دخلك هذا الشهر'), style: TextStyle(color: look.negative)),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard(this.label, this.value, this.color, this.icon);
  final String label;
  final String value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        margin: const EdgeInsets.all(4),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              IconBadge(icon: icon, color: color, size: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: Theme.of(context).textTheme.labelMedium),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(value,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(color: color, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// مصروف آخر الشهور في أعمدة، ومقارنته بالشهر اللي فات. الضغط على شهر بيفتحه.
class _MonthsCard extends StatelessWidget {
  const _MonthsCard();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final look = LookTheme.of(context);
    final text = Theme.of(context).textTheme;
    final months = s.recentMonths;
    final max = months.map((m) => m.expense).reduce((a, b) => a > b ? a : b);
    final prev = s.previousExpense;
    final now = s.period.contains(DateTime.now());
    final change = prev == null ? 0 : ((months.last.expense - prev) * 100 / prev).round();
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(tr('المصروف شهر بشهر'), style: const TextStyle(fontWeight: FontWeight.w700))),
                if (prev != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(change > 0 ? Icons.arrow_upward : (change < 0 ? Icons.arrow_downward : Icons.remove),
                          size: 16, color: change > 0 ? look.negative : look.positive),
                      Text('${change.abs()}%',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, color: change > 0 ? look.negative : look.positive)),
                    ],
                  ),
              ],
            ),
            if (prev != null)
              Text(
                now
                    ? tr('نفس الأيام من الشهر اللي فات: {0}', [s.fmt(prev)])
                    : tr('الشهر اللي قبله: {0}', [s.fmt(prev)]),
                style: text.bodySmall,
              ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final m in months)
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: '${periodName(m.period)} ${s.fmt(m.expense)}',
                      excludeSemantics: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: m.period == s.period ? null : () => s.goToPeriod(m.period),
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 2),
                              child: MoneyText(m.expense, size: 12),
                            ),
                            const SizedBox(height: 4),
                            TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0, end: max == 0 ? 0 : m.expense / max),
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 700),
                              curve: Curves.easeOutCubic,
                              builder: (_, v, _) => Container(
                                height: 4 + 84 * v,
                                margin: const EdgeInsets.symmetric(horizontal: 8),
                                decoration: BoxDecoration(
                                  color: look.accent.withValues(alpha: m.period == s.period ? 1 : 0.32),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            FittedBox(
                              child: Text(
                                DateFormat('MMM', lc).format(m.period.nameMonth),
                                style: text.labelMedium?.copyWith(
                                    fontWeight: m.period == s.period ? FontWeight.w800 : FontWeight.w500),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// أقرب 3 فواتير أو أقساط.
class _UpcomingBills extends StatelessWidget {
  const _UpcomingBills();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final look = LookTheme.of(context);
    final today = DateTime.now();
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BillsScreen())),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(children: [
                Expanded(child: Text(tr('الفواتير القريبة'), style: const TextStyle(fontWeight: FontWeight.w700))),
                const Icon(Icons.chevron_right),
              ]),
              for (final r in s.openReminders.take(3))
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    children: [
                      IconBadge(
                        icon: r.isInstallment ? Icons.event_repeat_outlined : Icons.event_note_outlined,
                        color: r.daysLate(today) > 0 ? look.negative : look.accent,
                        size: 36,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(r.billName),
                            Text(
                              switch (r.daysLate(today)) {
                                > 0 && final d => tr('متأخرة {0} يوم', [d]),
                                0 => tr('مستحقة اليوم'),
                                final d => tr('بعد {0} يوم', [-d]),
                              },
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: r.daysLate(today) > 0 ? look.negative : null),
                            ),
                          ],
                        ),
                      ),
                      Text(s.fmt(r.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard(this.t);
  final TransactionRecord t;

  @override
  Widget build(BuildContext context) {
    final look = LookTheme.of(context);
    final text = Theme.of(context).textTheme;
    final (icon, color, name) = switch (t.type) {
      TxType.transfer => (Icons.swap_horiz, look.accent, tr('تحويل')),
      TxType.saving => (Icons.savings_outlined, AppColors.saving, tr('إيداع ادخار')),
      _ => (
          iconFor(t.itemIcon ?? t.categoryIcon),
          Color(t.itemColor ?? t.categoryColor ?? 0xFF757575),
          t.itemName ?? t.categoryName ?? '—'
        ),
    };
    final (sign, amountColor) = switch (t.type) {
      TxType.income => ('+', look.positive),
      TxType.transfer => ('', look.accent),
      _ => ('-', look.negative),
    };
    return SizedBox(
      width: 168,
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openTransactionEditor(context, t),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  IconBadge(icon: icon, color: color, size: 36),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(DateFormat('d MMM', lc).format(t.date),
                        maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end, style: text.bodySmall),
                  ),
                ]),
                const SizedBox(height: 10),
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(t.note?.trim().isNotEmpty == true ? t.note!.trim() : (t.accountName ?? ''),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodySmall),
                const SizedBox(height: 6),
                MoneyText(t.amount, size: 17, color: amountColor, sign: sign),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.onAll});
  final String text;
  final VoidCallback? onAll;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 22, 12, 10),
        child: Row(
          children: [
            Expanded(
              child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            ),
            if (onAll != null) TextButton(onPressed: onAll, child: Text(tr('الكل'))),
          ],
        ),
      );
}

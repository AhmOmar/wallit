import 'sms_imports_screen.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../platform/web_support.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/icon_picker.dart';
import '../widgets/amount_badge.dart';
import '../widgets/icons.dart';
import '../widgets/period_header.dart';
import '../widgets/transaction_tile.dart';
import 'accounts_screen.dart';
import 'add_transaction_screen.dart';
import 'budgets_screen.dart';
import '../../l10n/l10n.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final sum = s.summary;
    if (s.loading || sum == null) return const Center(child: CircularProgressIndicator());
    final overdue = s.overdue;
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: s.refresh,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 110),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Row(
              children: [
                Text('WaLLIt',
                    style: theme.textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800, color: theme.colorScheme.primary)),
                const Spacer(),
                Text(_greeting(), style: theme.textTheme.titleSmall),
              ],
            ),
          ),
          if (shouldOfferIosInstall)
            Card(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: ListTile(
                leading: const IconBadge(icon: Icons.ios_share, color: AppColors.brand),
                title: Text(tr('ثبّت WaLLIt على الآيفون')),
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
                trailing: const Icon(Icons.chevron_left),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        alert.accountId != null ? AccountDetailScreen(alert.accountId!) : const BudgetsScreen(),
                  ),
                ),
              ),
            ),
          if (s.pendingImports > 0)
            Card(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: ListTile(
                leading: const IconBadge(icon: Icons.sms_outlined, color: Color(0xFF14B8A6)),
                title: Text(tr('{0} عملية من رسايل البنك مستنية تأكيدك', [s.pendingImports])),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SmsImportsScreen())),
              ),
            ),
          _SectionTitle(tr('حساباتي')),
          SizedBox(
            height: 118,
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
                _StatCard(tr('المتبقي'), s.fmt(sum.net), AppColors.amount(sum.net, theme.colorScheme.primary)!, Icons.account_balance_wallet_outlined),
              ],
            ),
          ),
          if (sum.income > 0) _SpendMeter(spent: sum.expense + sum.saving, income: sum.income),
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
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            IconBadge(icon: iconFor(c.icon), color: Color(c.color), size: 36),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    Expanded(child: Text(c.name)),
                                    Text(s.fmt(c.total), style: const TextStyle(fontWeight: FontWeight.w600)),
                                  ]),
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: LinearProgressIndicator(
                                      value: sum.expense == 0 ? 0 : c.total / sum.expense,
                                      minHeight: 6,
                                      color: Color(c.color),
                                      backgroundColor: Color(c.color).withValues(alpha: 0.12),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          _SectionTitle(tr('آخر الحركات')),
          if (s.transactions.isEmpty)
            Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                  child: Text(tr('لا توجد حركات في هذا الشهر بعد.\nاضغط "حركة جديدة" للبدء.'), textAlign: TextAlign.center)),
            )
          else
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  for (final t in s.transactions.take(5))
                    TransactionTile(t, onTap: () => openTransactionEditor(context, t)),
                ],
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
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(color: AppColors.brand.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 10)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('صافي الثروة'), style: t.labelLarge?.copyWith(color: Colors.white70)),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: AmountBadge(s.fmt(s.netWorth), s.netWorth,
                style: t.headlineLarge?.copyWith(fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 6),
          Text(tr('في الحسابات: {0}', [s.fmt(s.totalBalance)]), style: t.bodySmall?.copyWith(color: Colors.white70)),
          if (s.totalOwed > 0)
            Text(tr('مستحق لتطبيقات التمويل: {0}', [s.fmt(s.totalOwed)]),
                style: t.bodySmall?.copyWith(color: Colors.white70)),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(child: _HeroStat(tr('دخل الشهر'), s.fmt(sum.income), Icons.south_west, AppColors.income)),
              const SizedBox(width: 12),
              Expanded(child: _HeroStat(tr('مصروف الشهر'), s.fmt(sum.expense), Icons.north_east, AppColors.expense)),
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
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            CircleAvatar(radius: 16, backgroundColor: Colors.white, child: Icon(icon, size: 18, color: color)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

class _AccountCard extends StatelessWidget {
  const _AccountCard(this.a, this.balance);
  final Account a;
  final int balance;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final c = Color(a.color);
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AccountDetailScreen(a.id))),
        child: Container(
          width: 170,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(gradient: AppColors.cardGradient(c), borderRadius: BorderRadius.circular(22)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(iconFor(a.icon), color: Colors.white, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(a.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                ),
              ]),
              const Spacer(),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: AmountBadge(s.fmt(balance), balance,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              ),
              Text(accountTypeNames[a.type] ?? '', style: const TextStyle(color: Colors.white70, fontSize: 12)),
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
    final color = over ? AppColors.expense : (ratio > 0.8 ? const Color(0xFFF59E0B) : AppColors.income);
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
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 10,
                color: color,
                backgroundColor: color.withValues(alpha: 0.12),
              ),
            ),
            if (over) ...[
              const SizedBox(height: 8),
              Text(tr('مصروفاتك تجاوزت دخلك هذا الشهر'), style: TextStyle(color: AppColors.expense)),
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

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      );
}

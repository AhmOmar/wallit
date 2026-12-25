import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../billing/direct_billing.dart';
import '../../state/app_state.dart';

import 'accounts_screen.dart';
import 'add_transaction_screen.dart';
import 'budgets_screen.dart';
import 'dashboard_screen.dart';
import 'paywall_screen.dart';
import 'transactions_screen.dart';
import '../../l10n/l10n.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => HomeShellState();
}

class HomeShellState extends State<HomeShell> {
  static const home = 0, transactions = 1, budgets = 2, accounts = 3;
  int _index = home;

  /// الفئة اللي الحركات متفلترة عليها لما تتفتح من الرئيسية.
  int? _categoryId;
  int _opened = 0;

  /// يفتح تبويب من جوه أي شاشة في التبويبات. [categoryId] بيعرض حركات الفئة دي بس في الفترة الحالية.
  static void open(BuildContext context, int tab, {int? categoryId}) =>
      context.findAncestorStateOfType<HomeShellState>()?._go(tab, categoryId);

  void _go(int tab, [int? categoryId]) => setState(() {
        _index = tab;
        _categoryId = categoryId;
        _opened++;
      });

  void _add() {
    if (!context.read<AppState>().ensurePremium()) return;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddTransactionScreen()));
  }

  @override
  void initState() {
    super.initState();
    // مستخدم جديد أو انتهت تجربته: نعرض شاشة الاشتراك مرة عند الفتح (يقدر يقفلها ويتصفح).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final s = context.read<AppState>();
      if (mounted && s.readOnly && s.billing is! DirectBilling) openPaywall(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            if (s.readOnly) const _ReadOnlyBanner(),
            Expanded(
              child: switch (_index) {
                home => const DashboardScreen(),
                transactions => TransactionsScreen(key: ValueKey(_opened), categoryId: _categoryId),
                budgets => const BudgetsScreen(),
                _ => const AccountsScreen(),
              },
            ),
          ],
        ),
      ),
      bottomNavigationBar: _BottomBar(index: _index, onTap: _go, onAdd: _add),
    );
  }
}

/// الشريط السفلي: أربع شاشات وزرار الإضافة في النص.
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.index, required this.onTap, required this.onAdd});
  final int index;
  final void Function(int tab) onTap;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget item(int tab, IconData icon, IconData selectedIcon, String label) {
      final on = index == tab;
      final color = on ? scheme.primary : scheme.onSurfaceVariant;
      return Expanded(
        child: Semantics(
          selected: on,
          button: true,
          child: InkResponse(
            onTap: () => onTap(tab),
            radius: 40,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: on ? 0.16 : 0),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(on ? selectedIcon : icon, color: color),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    child: Text(label,
                        maxLines: 1,
                        style: TextStyle(fontSize: 12, color: color, fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Material(
      color: scheme.surfaceContainerLow.withValues(alpha: 0.92),
      shape: Border(top: BorderSide(color: scheme.onSurface.withValues(alpha: 0.10))),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            item(HomeShellState.home, Icons.home_outlined, Icons.home, tr('الرئيسية')),
            item(HomeShellState.transactions, Icons.receipt_long_outlined, Icons.receipt_long, tr('الحركات')),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: FloatingActionButton(
                onPressed: onAdd,
                tooltip: tr('حركة جديدة'),
                elevation: 2,
                shape: const CircleBorder(),
                child: const Icon(Icons.add, size: 30),
              ),
            ),
            item(HomeShellState.budgets, Icons.donut_large_outlined, Icons.donut_large, tr('الميزانيات')),
            item(HomeShellState.accounts, Icons.account_balance_wallet_outlined, Icons.account_balance_wallet, tr('الحسابات')),
          ],
        ),
      ),
    );
  }
}

class _ReadOnlyBanner extends StatelessWidget {
  const _ReadOnlyBanner();

  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0xFFFEF3C7),
        child: InkWell(
          onTap: () => openPaywall(context),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(children: [
              Icon(Icons.lock_clock, color: Color(0xFF92400E)),
              SizedBox(width: 10),
              Expanded(
                child: Text(tr('وضع العرض فقط: اشترك أو ابدأ تجربتك المجانية عشان تضيف وتعدّل'),
                    style: TextStyle(color: Color(0xFF92400E))),
              ),
              Icon(Icons.chevron_right, color: Color(0xFF92400E)),
            ]),
          ),
        ),
      );
}

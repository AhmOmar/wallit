import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../billing/direct_billing.dart';
import '../../state/app_state.dart';

import 'accounts_screen.dart';
import 'add_transaction_screen.dart';
import 'bills_screen.dart';
import 'dashboard_screen.dart';
import 'more_screen.dart';
import 'paywall_screen.dart';
import 'transactions_screen.dart';
import '../../l10n/l10n.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _pages = [
    DashboardScreen(),
    AccountsScreen(),
    TransactionsScreen(),
    BillsScreen(),
    MoreScreen(),
  ];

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
            Expanded(child: _pages[_index]),
          ],
        ),
      ),
      floatingActionButton: _index <= 2
          ? FloatingActionButton.extended(
              onPressed: () {
                if (!s.ensurePremium()) return;
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddTransactionScreen()));
              },
              icon: const Icon(Icons.add),
              label: Text(tr('حركة جديدة')),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: tr('الرئيسية')),
          NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), label: tr('الحسابات')),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: tr('الحركات')),
          NavigationDestination(icon: Icon(Icons.notifications_outlined), label: tr('الفواتير')),
          NavigationDestination(icon: Icon(Icons.more_horiz), label: tr('المزيد')),
        ],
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
              Icon(Icons.chevron_left, color: Color(0xFF92400E)),
            ]),
          ),
        ),
      );
}

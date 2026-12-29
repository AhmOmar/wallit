import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../widgets/icons.dart';
import 'categories_screen.dart' show askText;
import 'metal_assets.dart';
import '../look_theme.dart';
import '../../l10n/l10n.dart';

class SavingsAssetsScreen extends StatefulWidget {
  const SavingsAssetsScreen({super.key});

  @override
  State<SavingsAssetsScreen> createState() => _SavingsAssetsScreenState();
}

class _SavingsAssetsScreenState extends State<SavingsAssetsScreen> {
  List<SavingsGoal> _goals = [];
  List<Asset> _assets = [];
  int _netWorth = 0;

  @override
  void initState() {
    super.initState();
    _loadThenRefreshPrices();
  }

  /// يعرض المحفوظ على طول، وبعدها يحدّث أسعار الذهب والفضة لو فيه سبايك.
  Future<void> _loadThenRefreshPrices() async {
    final s = context.read<AppState>();
    await _load();
    await s.refreshMetalPrices();
    if (mounted) await _load();
  }

  Future<void> _load() async {
    final repo = context.read<AppState>().repo;
    final goals = await repo.getSavingsGoals();
    final assets = await repo.getAssets();
    final nw = await repo.netWorth();
    if (!mounted) return;
    setState(() {
      _goals = goals;
      _assets = assets;
      _netWorth = nw;
    });
  }

  Future<void> _do(Future<void> Function() action) async {
    await action();
    if (mounted) await context.read<AppState>().refresh();
    await _load();
  }

  Future<void> _deleteMetal(Asset a) async {
    final refund = await confirmDeleteMetal(context, a);
    if (refund == null || !mounted) return;
    await context.read<AppState>().run((r) => r.deleteAsset(a.id, refund: refund));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: Text(tr('المدخرات والأصول'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Card(
            margin: const EdgeInsets.all(12),
            child: ListTile(
              leading: const Icon(Icons.account_balance),
              title: Text(tr('صافي الثروة')),
              subtitle: Text(tr('أرصدة الحسابات + المدخرات + الأصول')),
              trailing: Text(s.fmt(_netWorth),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(color: LookTheme.of(context).amount(_netWorth))),
            ),
          ),
          ListTile(
            title: Text(tr('أهداف الادخار'), style: TextStyle(fontWeight: FontWeight.bold)),
            trailing: IconButton(
              icon: const Icon(Icons.add),
              onPressed: () async {
                final name = await askText(context, tr('اسم الهدف (مثال: سيارة)'));
                if (name == null || name.isEmpty || !context.mounted) return;
                final target = Money.parse(await askText(context, tr('المبلغ المستهدف')) ?? '');
                if (target == null || target == 0) return;
                await _do(() => s.repo.addSavingsGoal(name, target));
              },
            ),
          ),
          for (final g in _goals)
            ListTile(
              leading: const Icon(Icons.savings_outlined),
              title: Text(g.name),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 4),
                  LinearProgressIndicator(value: g.progress),
                  const SizedBox(height: 4),
                  Text(tr('{0} من {1}', [s.fmt(g.savedAmount), s.fmt(g.targetAmount)])),
                ],
              ),
              trailing: IconButton(
                tooltip: tr('إيداع'),
                icon: const Icon(Icons.add_circle_outline),
                onPressed: () async {
                  final amount = Money.parse(await askText(context, tr('مبلغ الإيداع في {0}', [g.name])) ?? '');
                  if (amount == null || amount == 0) return;
                  await _do(() => s.repo.contributeToGoal(g.id, amount, accountId: s.settings.defaultAccountId));
                },
              ),
            ),
          const Divider(),
          ListTile(
            title: Text(tr('الأصول'), style: TextStyle(fontWeight: FontWeight.bold)),
            trailing: PopupMenuButton<String>(
              icon: const Icon(Icons.add),
              itemBuilder: (_) =>
                  [for (final e in assetTypeNames.entries) PopupMenuItem(value: e.key, child: Text(e.value))],
              onSelected: (type) async {
                if (type == 'gold' || type == 'silver') {
                  if (await showMetalForm(context, type: type)) await _load();
                  return;
                }
                final name = await askText(context, tr('اسم الأصل ({0})', [assetTypeNames[type]]));
                if (name == null || name.isEmpty || !context.mounted) return;
                final value = Money.parse(await askText(context, tr('القيمة الحالية')) ?? '');
                if (value == null) return;
                await _do(() => s.repo.addAsset(name, type, value));
              },
            ),
          ),
          MetalPricesCard(assets: _assets, onChanged: _load),
          for (final a in _assets)
            if (a.isMetal)
              MetalAssetTile(
                a,
                onTap: () async {
                  if (await showMetalForm(context, type: a.type, asset: a)) await _load();
                },
                onLongPress: () => _deleteMetal(a),
              )
            else
              ListTile(
                leading: const Icon(Icons.diamond_outlined),
                title: Text(a.name),
                subtitle: Text(assetTypeNames[a.type] ?? a.type),
                trailing: Text(s.fmt(a.currentValue), style: TextStyle(color: LookTheme.of(context).amount(a.currentValue))),
                onTap: () async {
                  final v = Money.parse(await askText(context, tr('تحديث قيمة {0}', [a.name])) ?? '');
                  if (v != null) await _do(() => s.repo.updateAssetValue(a.id, v));
                },
                onLongPress: () => _do(() => s.repo.deleteAsset(a.id)),
              ),
        ],
      ),
    );
  }
}

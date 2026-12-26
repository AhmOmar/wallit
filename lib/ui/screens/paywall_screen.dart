import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../billing/billing.dart';
import '../../state/app_state.dart';
import '../look_theme.dart';
import '../../l10n/l10n.dart';

/// روابط الشروط وسياسة الخصوصية (مطلوبة من Apple و Google لأي اشتراك متجدد).
const termsUrl = String.fromEnvironment('TERMS_URL', defaultValue: 'https://example.com/wallit/terms');
const privacyUrl = String.fromEnvironment('PRIVACY_URL', defaultValue: 'https://example.com/wallit/privacy');

Future<void> openPaywall(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const PaywallScreen()));

class PaywallScreen extends StatefulWidget {
  const PaywallScreen({super.key});

  @override
  State<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends State<PaywallScreen> {
  List<Plan>? _plans;
  Plan? _selected;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final billing = context.read<AppState>().billing;
    try {
      final plans = await billing.plans();
      if (!mounted) return;
      setState(() {
        _plans = plans;
        _selected = plans.isEmpty ? null : plans.first;
        _error = billing.available ? (plans.isEmpty ? tr('لا توجد باقات متاحة الآن') : null) : tr('الاشتراكات غير مفعلة في هذه النسخة');
      });
    } catch (_) {
      if (mounted) setState(() => _error = tr('تعذر تحميل الباقات. تأكد من الاتصال بالإنترنت.'));
    }
  }

  Future<void> _buy() async {
    final plan = _selected;
    if (plan == null) return;
    setState(() => _busy = true);
    final r = await context.read<AppState>().billing.purchase(plan);
    if (!mounted) return;
    setState(() => _busy = false);
    if (r == PurchaseOutcome.success) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('تم تفعيل اشتراكك. شكراً لك!'))));
    } else if (r == PurchaseOutcome.failed) {
      setState(() => _error = tr('لم تتم العملية. حاول مرة أخرى.'));
    }
  }

  Future<void> _restore() async {
    setState(() => _busy = true);
    final ok = await context.read<AppState>().billing.restore();
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() => _error = tr('لا يوجد اشتراك سابق على هذا الحساب'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final theme = Theme.of(context);
    final plan = _selected;
    final trial = plan?.trialDays;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: LookTheme.of(context).hero),
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.topStart,
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  children: [
                    const Icon(Icons.workspace_premium, size: 64, color: Color(0xFFFCD34D)),
                    const SizedBox(height: 12),
                    Text(
                      s.billing.isPremium ? tr('أنت مشترك في Walletak Premium') : 'Walletak Premium',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.billing.isPremium
                          ? _status(s.billing)
                          : tr('تحكم كامل في فلوسك: حسابات، ميزانيات، تقارير، ونسخ احتياطي'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 24),
                    for (final (icon, text) in [
                      (Icons.account_balance_wallet_outlined, tr('حسابات وحركات وتحويلات بلا حدود')),
                      (Icons.donut_large, tr('ميزانيات شهرية بتنبيهات')),
                      (Icons.bar_chart, tr('تقارير ومقارنات شهرية')),
                      (Icons.palette_outlined, tr('أكثر من 300 أيقونة وألوان بلا حدود')),
                      (Icons.cloud_upload_outlined, tr('نسخ احتياطي وتصدير Excel')),
                      (Icons.fingerprint, tr('قفل بالبصمة والوجه')),
                    ])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(children: [
                          CircleAvatar(
                            radius: 16,
                            backgroundColor: Colors.white.withValues(alpha: 0.15),
                            child: Icon(icon, size: 18, color: Colors.white),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: Text(text, style: const TextStyle(color: Colors.white))),
                        ]),
                      ),
                    const SizedBox(height: 20),
                    if (!s.billing.isPremium) ...[
                      if (_plans == null && _error == null)
                        const Center(child: CircularProgressIndicator(color: Colors.white)),
                      for (final p in _plans ?? const <Plan>[]) _PlanCard(p, p == _selected, () => setState(() => _selected = p)),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFECACA))),
                        ),
                    ],
                  ],
                ),
              ),
              if (!s.billing.isPremium)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: LookTheme.of(context).palette.hero,
                        ),
                        onPressed: plan == null || _busy ? null : _buy,
                        child: _busy
                            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                            : Text(trial != null ? tr('ابدأ {0} أيام مجاناً', [trial]) : tr('اشترك الآن')),
                      ),
                      if (plan != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            trial != null
                                ? tr('مجاناً لمدة {0} أيام، ثم {1} {2} بتجديد تلقائي. ألغِ في أي وقت من إعدادات المتجر قبل نهاية التجربة ولن يُخصم شيء.', [trial, plan.priceString, plan.annual ? tr('سنوياً') : tr('شهرياً')])
                                : tr('{0} {1} بتجديد تلقائي. ألغِ في أي وقت من إعدادات المتجر.', [plan.priceString, plan.annual ? tr('سنوياً') : tr('شهرياً')]),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TextButton(
                      onPressed: _busy ? null : _restore,
                      child: Text(tr('استرجاع المشتريات'), style: TextStyle(color: Colors.white)),
                    ),
                    TextButton(
                      onPressed: () => launchUrl(Uri.parse(termsUrl)),
                      child: Text(tr('الشروط'), style: TextStyle(color: Colors.white70)),
                    ),
                    TextButton(
                      onPressed: () => launchUrl(Uri.parse(privacyUrl)),
                      child: Text(tr('الخصوصية'), style: TextStyle(color: Colors.white70)),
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

  static String _status(Billing b) {
    final d = b.expiresAt;
    final when = d == null ? '' : DateFormat('d MMMM yyyy', lc).format(d);
    if (b.inTrial) return d == null ? tr('أنت في فترة التجربة المجانية') : tr('تجربتك المجانية تنتهي {0}', [when]);
    return d == null ? tr('اشتراكك فعّال') : tr('اشتراكك فعّال ويتجدد {0}', [when]);
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard(this.plan, this.selected, this.onTap);
  final Plan plan;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: selected ? 0.22 : 0.08),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: selected ? Colors.white : Colors.white24, width: selected ? 2 : 1),
            ),
            child: Row(
              children: [
                Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off, color: Colors.white),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(plan.annual ? tr('سنوي') : tr('شهري'),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                      if (plan.trialDays != null)
                        Text(tr('{0} أيام مجاناً', [plan.trialDays]), style: const TextStyle(color: Color(0xFFFCD34D))),
                    ],
                  ),
                ),
                Text(plan.priceString, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        ),
      );
}

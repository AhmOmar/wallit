import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../billing/billing.dart';
import '../../state/app_state.dart';
import '../theme.dart';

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
        _error = billing.available ? (plans.isEmpty ? 'لا توجد باقات متاحة الآن' : null) : 'الاشتراكات غير مفعلة في هذه النسخة';
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر تحميل الباقات. تأكد من الاتصال بالإنترنت.');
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
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تفعيل اشتراكك. شكراً لك!')));
    } else if (r == PurchaseOutcome.failed) {
      setState(() => _error = 'لم تتم العملية. حاول مرة أخرى.');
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
      setState(() => _error = 'لا يوجد اشتراك سابق على هذا الحساب');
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
        decoration: const BoxDecoration(gradient: AppColors.heroGradient),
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
                      s.billing.isPremium ? 'أنت مشترك في WaLLIt Premium' : 'WaLLIt Premium',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.billing.isPremium
                          ? _status(s.billing)
                          : 'تحكم كامل في فلوسك: حسابات، ميزانيات، تقارير، ونسخ احتياطي',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 24),
                    for (final (icon, text) in const [
                      (Icons.account_balance_wallet_outlined, 'حسابات وحركات وتحويلات بلا حدود'),
                      (Icons.donut_large, 'ميزانيات شهرية بتنبيهات'),
                      (Icons.bar_chart, 'تقارير ومقارنات شهرية'),
                      (Icons.palette_outlined, 'أكثر من 300 أيقونة وألوان بلا حدود'),
                      (Icons.cloud_upload_outlined, 'نسخ احتياطي وتصدير Excel'),
                      (Icons.fingerprint, 'قفل بالبصمة والوجه'),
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
                          foregroundColor: AppColors.brandDeep,
                        ),
                        onPressed: plan == null || _busy ? null : _buy,
                        child: _busy
                            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                            : Text(trial != null ? 'ابدأ $trial أيام مجاناً' : 'اشترك الآن'),
                      ),
                      if (plan != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            trial != null
                                ? 'مجاناً لمدة $trial أيام، ثم ${plan.priceString} ${plan.annual ? 'سنوياً' : 'شهرياً'} '
                                    'بتجديد تلقائي. ألغِ في أي وقت من إعدادات المتجر قبل نهاية التجربة ولن يُخصم شيء.'
                                : '${plan.priceString} ${plan.annual ? 'سنوياً' : 'شهرياً'} بتجديد تلقائي. ألغِ في أي وقت من إعدادات المتجر.',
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
                      child: const Text('استرجاع المشتريات', style: TextStyle(color: Colors.white)),
                    ),
                    TextButton(
                      onPressed: () => launchUrl(Uri.parse(termsUrl)),
                      child: const Text('الشروط', style: TextStyle(color: Colors.white70)),
                    ),
                    TextButton(
                      onPressed: () => launchUrl(Uri.parse(privacyUrl)),
                      child: const Text('الخصوصية', style: TextStyle(color: Colors.white70)),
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
    final when = d == null ? '' : DateFormat('d MMMM yyyy', 'ar').format(d);
    if (b.inTrial) return d == null ? 'أنت في فترة التجربة المجانية' : 'تجربتك المجانية تنتهي $when';
    return d == null ? 'اشتراكك فعّال' : 'اشتراكك فعّال ويتجدد $when';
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
                      Text(plan.annual ? 'سنوي' : 'شهري',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                      if (plan.trialDays != null)
                        Text('${plan.trialDays} أيام مجاناً', style: const TextStyle(color: Color(0xFFFCD34D))),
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

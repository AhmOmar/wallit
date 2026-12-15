import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../billing/direct_billing.dart';
import '../../services/data_tools.dart';
import '../../state/app_state.dart';
import '../theme.dart';

/// يقفل التطبيق في نسخة البيع المباشر لو مفيش ترخيص فعّال، ويحدّث الترخيص كل ما المستخدم يرجع للتطبيق.
class LicenseGate extends StatefulWidget {
  const LicenseGate({super.key, required this.child});
  final Widget child;

  @override
  State<LicenseGate> createState() => _LicenseGateState();
}

class _LicenseGateState extends State<LicenseGate> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final b = context.read<AppState>().billing;
    if (state == AppLifecycleState.resumed && b is DirectBilling) b.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final b = s.billing;
    if (b is DirectBilling && !b.isPremium) return const LicenseScreen(locked: true);
    return widget.child;
  }
}

Future<void> openLicenseScreen(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LicenseScreen()));

class LicenseScreen extends StatefulWidget {
  const LicenseScreen({super.key, this.locked = false});
  final bool locked;

  @override
  State<LicenseScreen> createState() => _LicenseScreenState();
}

class _LicenseScreenState extends State<LicenseScreen> {
  bool _checking = false;
  String? _msg;

  DirectBilling get _b => context.read<AppState>().billing as DirectBilling;

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _msg = null;
    });
    final ok = await _b.refresh();
    if (!mounted) return;
    setState(() {
      _checking = false;
      if (!ok) {
        _msg = 'مفيش اتصال بالإنترنت. اتأكد من النت وجرب تاني.';
      } else if (!_b.isPremium) {
        _msg = 'لسه مفيش تفعيل على الجهاز ده. لو دفعت، استنى لحد ما نراجع الإيصال (عادة خلال ساعات).';
      }
    });
    if (ok && _b.isPremium && !widget.locked && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('الترخيص محدّث')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final b = s.billing as DirectBilling;
    final (icon, title, body) = _texts(b);
    final df = DateFormat('d MMMM yyyy', 'ar');
    final renew = b.license?.plan == 'annual' || b.lockReason == LockReason.subscriptionEnded;

    return Scaffold(
      appBar: widget.locked ? null : AppBar(title: const Text('الترخيص والاشتراك')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(gradient: AppColors.heroGradient, borderRadius: BorderRadius.circular(28)),
              child: Column(
                children: [
                  Icon(icon, size: 56, color: Colors.white),
                  const SizedBox(height: 12),
                  Text(title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text(body, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                leading: const Icon(Icons.phone_android),
                title: const Text('كود جهازك'),
                subtitle: Text(b.deviceCode,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
                trailing: IconButton(
                  tooltip: 'نسخ',
                  icon: const Icon(Icons.copy),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: b.deviceCode));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اتنسخ كود الجهاز')));
                  },
                ),
              ),
            ),
            if (b.license != null && b.isPremium)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.verified, color: AppColors.income),
                  title: Text(switch (b.license!.plan) {
                    'trial' => 'تجربة مجانية',
                    'annual' => 'اشتراك سنوي',
                    'lifetime' => 'شراء مرة واحدة',
                    _ => b.license!.plan,
                  }),
                  subtitle: Text(b.license!.expiresAt == null
                      ? 'التحديثات المتاحة لحد ${df.format(b.license!.updatesUntil)}'
                      : 'ينتهي ${df.format(b.license!.expiresAt!)}'),
                ),
              ),
            if (b.lockReason != LockReason.needsInternet || b.everReachedServer) ...[
              const SizedBox(height: 8),
              Text(renew ? 'جدد اشتراكك' : 'اختار الباقة', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              for (final p in b.directPlans)
                Card(
                  child: ListTile(
                    title: Text(p.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(p.note),
                    trailing: FilledButton(
                      onPressed: () => launchUrl(b.purchaseUri(p.id), mode: LaunchMode.externalApplication),
                      child: Text('${p.price} ج.م'),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'الدفع بـ InstaPay${b.instapay.isEmpty ? '' : ' على ${b.instapay}'}. بعد التحويل ارفع صورة الإيصال في صفحة الشراء، '
                  'وأول ما نراجعه هيتفعل التطبيق على الجهاز ده تلقائياً.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _checking ? null : _check,
              icon: _checking
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.refresh),
              label: Text(b.lockReason == LockReason.needsInternet ? 'ابدأ التجربة المجانية' : 'تحقق من التفعيل'),
            ),
            if (_msg != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_msg!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.expense)),
              ),
            if (widget.locked) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => DataTools(s.repo).shareBackup(),
                icon: const Icon(Icons.cloud_upload_outlined),
                label: const Text('حفظ نسخة من بياناتك'),
              ),
              const SizedBox(height: 4),
              const Text('بياناتك محفوظة على موبايلك ومش هتتمسح، وهترجعلك أول ما التطبيق يتفعل.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
            ],
          ],
        ),
      ),
    );
  }

  (IconData, String, String) _texts(DirectBilling b) => switch (b.lockReason) {
        LockReason.needsInternet => (
            Icons.wifi_off,
            'أهلاً بيك في WaLLIt',
            'اتصل بالإنترنت مرة واحدة عشان تبدأ تجربتك المجانية 7 أيام. بعد كده التطبيق بيشتغل من غير نت.'
          ),
        LockReason.trialEnded => (
            Icons.hourglass_bottom,
            'خلصت التجربة المجانية',
            'اشترك عشان تكمل استخدام التطبيق. بياناتك كلها محفوظة.'
          ),
        LockReason.subscriptionEnded => (
            Icons.event_busy,
            'انتهى اشتراكك السنوي',
            'جدد اشتراكك عشان التطبيق يرجع يشتغل. بياناتك كلها محفوظة.'
          ),
        LockReason.updateNotCovered => (
            Icons.system_update,
            'النسخة دي أحدث من ترخيصك',
            'الشراء مرة واحدة بيشمل النسخة اللي اشتريتها بس. اشترك سنوياً عشان التحديثات، أو رجّع النسخة القديمة.'
          ),
        LockReason.clockChanged => (
            Icons.schedule,
            'تاريخ الموبايل مش مظبوط',
            'ظبط التاريخ والوقت تلقائي من الإعدادات واتصل بالإنترنت، وبعدين اضغط تحقق.'
          ),
        LockReason.revoked => (
            Icons.block,
            'الترخيص ده متوقف',
            'تواصل معانا لو شايف إن ده حصل بالغلط.'
          ),
        LockReason.none => (Icons.workspace_premium, 'WaLLIt مفعّل', 'شكراً إنك مشترك معانا.'),
      };
}

import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../billing/direct_billing.dart';
import '../../services/data_tools.dart';
import '../../state/app_state.dart';
import '../look_theme.dart';
import '../../l10n/l10n.dart';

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
        _msg = tr('مفيش اتصال بالإنترنت. اتأكد من النت وجرب تاني.');
      } else if (!_b.isPremium) {
        _msg = tr('لسه مفيش تفعيل على الجهاز ده. لو دفعت، استنى لحد ما نراجع الإيصال (عادة خلال ساعات).');
      }
    });
    if (ok && _b.isPremium && !widget.locked && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('الترخيص محدّث'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final b = s.billing as DirectBilling;
    final (icon, title, body) = _texts(b);
    final df = DateFormat('d MMMM yyyy', lc);
    final renew = b.license?.plan == 'annual' || b.lockReason == LockReason.subscriptionEnded;

    return Scaffold(
      appBar: widget.locked ? null : AppBar(title: Text(tr('الترخيص والاشتراك'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(gradient: LookTheme.of(context).hero, borderRadius: BorderRadius.circular(28)),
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
                title: Text(tr('كود جهازك')),
                subtitle: Text(b.deviceCode,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
                trailing: IconButton(
                  tooltip: tr('نسخ'),
                  icon: const Icon(Icons.copy),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: b.deviceCode));
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('اتنسخ كود الجهاز'))));
                  },
                ),
              ),
            ),
            if (b.license != null && b.isPremium)
              Card(
                child: ListTile(
                  leading: Icon(Icons.verified, color: LookTheme.of(context).positive),
                  title: Text(switch (b.license!.plan) {
                    'trial' => tr('تجربة مجانية'),
                    'annual' => tr('اشتراك سنوي'),
                    'lifetime' => tr('شراء مرة واحدة'),
                    _ => b.license!.plan,
                  }),
                  subtitle: Text(b.license!.expiresAt == null
                      ? tr('التحديثات المتاحة لحد {0}', [df.format(b.license!.updatesUntil)])
                      : tr('ينتهي {0}', [df.format(b.license!.expiresAt!)])),
                ),
              ),
            if (b.lockReason != LockReason.needsInternet || b.everReachedServer) ...[
              const SizedBox(height: 8),
              Text(renew ? tr('جدد اشتراكك') : tr('اختار الباقة'), style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              for (final p in b.directPlans)
                Card(
                  child: ListTile(
                    title: Text(tr(p.title), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(tr(p.note)),
                    trailing: FilledButton(
                      onPressed: () => launchUrl(b.purchaseUri(p.id), mode: LaunchMode.externalApplication),
                      child: Text('E£ ${p.price}'),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  tr('الدفع بـ InstaPay{0}. بعد التحويل ارفع صورة الإيصال في صفحة الشراء، وأول ما نراجعه هيتفعل التطبيق على الجهاز ده تلقائياً.', [b.instapay.isEmpty ? '' : tr(' على {0}', [b.instapay])]),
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
              label: Text(b.lockReason == LockReason.needsInternet ? tr('ابدأ التجربة المجانية') : tr('تحقق من التفعيل')),
            ),
            if (_msg != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_msg!, textAlign: TextAlign.center, style: TextStyle(color: LookTheme.of(context).negative)),
              ),
            if (widget.locked) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => DataTools(s.repo).shareBackup(),
                icon: const Icon(Icons.cloud_upload_outlined),
                label: Text(tr('حفظ نسخة من بياناتك')),
              ),
              const SizedBox(height: 4),
              Text(tr('بياناتك محفوظة على موبايلك ومش هتتمسح، وهترجعلك أول ما التطبيق يتفعل.'),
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
            tr('أهلاً بيك في Walletak'),
            tr('اتصل بالإنترنت مرة واحدة عشان تبدأ تجربتك المجانية 7 أيام. بعد كده التطبيق بيشتغل من غير نت.')
          ),
        LockReason.trialEnded => (
            Icons.hourglass_bottom,
            tr('خلصت التجربة المجانية'),
            tr('اشترك عشان تكمل استخدام التطبيق. بياناتك كلها محفوظة.')
          ),
        LockReason.subscriptionEnded => (
            Icons.event_busy,
            tr('انتهى اشتراكك السنوي'),
            tr('جدد اشتراكك عشان التطبيق يرجع يشتغل. بياناتك كلها محفوظة.')
          ),
        LockReason.updateNotCovered => (
            Icons.system_update,
            tr('النسخة دي أحدث من ترخيصك'),
            tr('الشراء مرة واحدة بيشمل النسخة اللي اشتريتها بس. اشترك سنوياً عشان التحديثات، أو رجّع النسخة القديمة.')
          ),
        LockReason.clockChanged => (
            Icons.schedule,
            tr('تاريخ الموبايل مش مظبوط'),
            tr('ظبط التاريخ والوقت تلقائي من الإعدادات واتصل بالإنترنت، وبعدين اضغط تحقق.')
          ),
        LockReason.revoked => (
            Icons.block,
            tr('الترخيص ده متوقف'),
            tr('تواصل معانا لو شايف إن ده حصل بالغلط.')
          ),
        LockReason.none => (Icons.workspace_premium, tr('Walletak مفعّل'), tr('شكراً إنك مشترك معانا.')),
      };
}

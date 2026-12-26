import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../platform/web_support.dart';
import '../../state/app_state.dart';
import '../look_theme.dart';
import '../../l10n/l10n.dart';

/// يطلب البصمة أو الوجه (أو رمز الهاتف) عند فتح التطبيق، وبعد الرجوع له لو غاب أكثر من دقيقة.
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  final _auth = LocalAuthentication();
  // على الويب: القفل مربوط بالمتصفح اللي اتفعّل فيه. من غير مفتاحه (نسخة احتياطية من جهاز تاني) منقفلش المستخدم بره.
  static bool _enabled(AppState s) => s.settings.appLock && (!kIsWeb || WebLock.enrolled);
  late bool _locked = _enabled(context.read<AppState>());
  DateTime? _pausedAt;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_locked) WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final enabled = _enabled(context.read<AppState>());
    if (!enabled) return;
    if (state == AppLifecycleState.paused) _pausedAt = DateTime.now();
    if (state == AppLifecycleState.resumed && _pausedAt != null && !_busy) {
      if (DateTime.now().difference(_pausedAt!) > const Duration(minutes: 1)) {
        setState(() => _locked = true);
        _unlock();
      }
      _pausedAt = null;
    }
  }

  Future<void> _unlock() async {
    if (_busy) return;
    _busy = true;
    try {
      final ok = kIsWeb
          ? await WebLock.unlock()
          : await _auth.authenticate(
              localizedReason: tr('افتح Walletak'),
              persistAcrossBackgrounding: true,
            );
      if (ok && mounted) setState(() => _locked = false);
    } on LocalAuthException {
      // الجهاز بدون قفل أو تم الإلغاء: يبقى القفل وزر المحاولة ظاهر.
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_locked) return widget.child;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: LookTheme.of(context).hero),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_rounded, size: 64, color: Colors.white),
              const SizedBox(height: 16),
              Text(tr('Walletak مقفول'),
                  style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 24),
              FilledButton.tonalIcon(
                onPressed: _unlock,
                icon: const Icon(Icons.fingerprint),
                label: Text(tr('افتح بالبصمة')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// يتأكد إن الجهاز يدعم القفل قبل تفعيله، ويطلب تأكيد الهوية.
Future<bool> confirmCanLock() async {
  if (kIsWeb) return await WebLock.available() && await WebLock.enroll();
  final auth = LocalAuthentication();
  try {
    if (!await auth.isDeviceSupported()) return false;
    return await auth.authenticate(localizedReason: tr('تأكيد تفعيل قفل التطبيق'));
  } on LocalAuthException {
    return false;
  }
}

import 'dart:io' show Platform;
import 'dart:typed_data';
import 'dart:ui' show PlatformDispatcher;

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'billing/billing.dart';
import 'billing/direct_billing.dart';
import 'billing/license.dart';
import 'billing/revenuecat_billing.dart';
import 'core/look.dart';
import 'data/app_database.dart';
import 'data/finance_repository.dart';
import 'services/auto_backup.dart';
import 'services/sms_inbox.dart';
import 'state/app_state.dart';
import 'ui/screens/home_shell.dart';
import 'ui/screens/license_screen.dart';
import 'ui/screens/lock_gate.dart';
import 'ui/screens/paywall_screen.dart';
import 'ui/look_theme.dart';
import 'ui/theme.dart';

/// مفاتيح RevenueCat العامة تُمرَّر وقت البناء:
/// flutter build appbundle --dart-define=RC_ANDROID_KEY=goog_xxx --dart-define=RC_IOS_KEY=appl_xxx
const _rcAndroidKey = String.fromEnvironment('RC_ANDROID_KEY');
const _rcIosKey = String.fromEnvironment('RC_IOS_KEY');

/// نسخة البيع المباشر (APK + InstaPay): رابط سكريبت Google Sheet والمفتاح العام للترخيص.
/// flutter build apk --dart-define=LICENSE_SERVER_URL=https://script.google.com/macros/s/.../exec
///   --dart-define=LICENSE_KEY_N=... --dart-define=BUILD_DATE=$(date +%s000)
const _licenseServer = String.fromEnvironment('LICENSE_SERVER_URL');
const _licenseKeyN = String.fromEnvironment('LICENSE_KEY_N');
const _buildDateMs = int.fromEnvironment('BUILD_DATE');

/// نسخة الويب التجريبية (tool/build_web.sh): كل المميزات مفتوحة.
const _webTrial = bool.fromEnvironment('WEB_TRIAL');

final appNavigatorKey = GlobalKey<NavigatorState>();

Billing _createBilling() {
  if (kIsWeb) return _webTrial || !kReleaseMode ? FreeBilling() : UnconfiguredBilling();
  if (_licenseServer.isNotEmpty && _licenseKeyN.isNotEmpty && Platform.isAndroid) {
    return DirectBilling(
      serverUrl: _licenseServer,
      verifier: LicenseVerifier.fromJwk(_licenseKeyN),
      buildDate: _buildDateMs == 0 ? null : DateTime.fromMillisecondsSinceEpoch(_buildDateMs),
    );
  }
  final key = Platform.isIOS ? _rcIosKey : (Platform.isAndroid ? _rcAndroidKey : '');
  if (key.isNotEmpty) return RevenueCatBilling(key);
  // بدون مفتاح: التطوير مفتوح بالكامل، لكن نسخة النشر لا تفتح أي ميزة حتى لا يخرج التطبيق مجانياً بالخطأ.
  return kReleaseMode ? UnconfiguredBilling() : FreeBilling();
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // محاولة تعديل بدون اشتراك ليست خطأ: شاشة الاشتراك تظهر بدلاً منها.
  PlatformDispatcher.instance.onError = (e, _) => e is PremiumRequired;
  await initializeDateFormatting('ar');
  await initializeDateFormatting('en');
  final db = await AppDatabase.open(); // تُنشأ القاعدة تلقائياً عند أول تشغيل
  final billing = _createBilling();
  // البيع المباشر: لو مفيش نت، init بيكمل بالترخيص المحفوظ بدل ما يعلّق التطبيق.
  await billing.init().timeout(const Duration(seconds: 15), onTimeout: () {});
  final state = AppState(FinanceRepository(db), billing: billing)
    ..onPremiumRequired = () {
      final ctx = appNavigatorKey.currentContext;
      if (ctx != null) openPaywall(ctx);
    };
  await state.init();
  // النسخ التلقائي: لو ميعاد نسخة فات والموبايل مكانش شغّلها، تتعمل دلوقتي في الخلفية.
  AutoBackup.onAppStart(db.path);
  // رسايل البنوك الجديدة تتقري في الخلفية لو المستخدم سمح قبل كده.
  _scanSmsInBackground(state);
  // أسعار الذهب والفضة، لو المستخدم مسجل سبايك.
  _refreshMetalsInBackground(state);
  runApp(ChangeNotifierProvider.value(value: state, child: const WallitApp()));
}

Future<void> _scanSmsInBackground(AppState state) async {
  try {
    if ((await SmsInbox.status()).anySource) await state.importSms((since) => SmsInbox.read(since: since));
  } catch (_) {}
}

Future<void> _refreshMetalsInBackground(AppState state) async {
  try {
    await state.refreshMetalPrices();
  } catch (_) {}
}

class WallitApp extends StatelessWidget {
  const WallitApp({super.key});

  @override
  Widget build(BuildContext context) {
    final mode = context.select<AppState, String>((s) => s.settings.themeMode);
    final lang = context.select<AppState, String>((s) => s.language);
    final look = context.select<AppState, Look>((s) => s.settings.look);
    final photo = context.select<AppState, Uint8List?>((s) => s.wallpaper);
    return MaterialApp(
      navigatorKey: appNavigatorKey,
      title: 'Walletak',
      debugShowCheckedModeBanner: false,
      // تغيير اللغة بيعيد بناء الشاشات كلها عشان كل النصوص تتترجم.
      key: ValueKey(lang),
      locale: Locale(lang),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: buildTheme(LookTheme(look: look, dark: false, photo: photo)),
      darkTheme: buildTheme(LookTheme(look: look, dark: true, photo: photo)),
      themeMode: look.alwaysDark ? ThemeMode.dark : themeModeFrom(mode),
      home: const LicenseGate(child: LockGate(child: HomeShell())),
    );
  }
}

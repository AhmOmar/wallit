import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wallit/billing/direct_billing.dart';
import 'package:wallit/billing/license.dart';
import 'package:wallit/data/app_database.dart';
import 'package:wallit/data/finance_repository.dart';
import 'package:wallit/main.dart';
import 'package:wallit/state/app_state.dart';

class FixedDevice implements DeviceIdSource {
  FixedDevice(this.id);
  final String id;
  @override
  Future<String> androidId() async => id;
}

class MemStore implements LicenseStore {
  Map<String, String>? lic;
  int seen = 0;
  @override
  Future<Map<String, String>?> load() async => lic;
  @override
  Future<void> save(Map<String, String> l) async => lic = l;
  @override
  Future<int> lastSeen() async => seen;
  @override
  Future<void> setLastSeen(int ms) async => seen = ms;
}

void main() {
  sqfliteFfiInit();
  // تراخيص حقيقية موقّعة من Code.gs (node --test server/test/code_test.js)
  final fx = jsonDecode(File('test/fixtures/server_licenses.json').readAsStringSync()) as Map<String, dynamic>;
  final verifier = LicenseVerifier.fromJwk(fx['n'] as String);
  final device = fx['device'] as String;
  final trial = fx['trial'] as Map<String, dynamic>;
  final lifetime = fx['lifetime'] as Map<String, dynamic>;
  final trialLic = License.tryParse(trial['payload'] as String, trial['sig'] as String)!;

  test('كود الجهاز ثابت وبالشكل الصح', () {
    expect(deviceCodeFrom('test-android-id'), device, reason: 'نفس الكود في اختبارات السيرفر');
    final a = deviceCodeFrom('9774d56d682e549c');
    expect(a, matches(RegExp(r'^[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}$')));
    expect(deviceCodeFrom('9774d56d682e549c'), a);
    expect(deviceCodeFrom('another-device'), isNot(a));
  });

  test('التطبيق يقبل توقيع السكريبت ويرفض أي تعديل أو جهاز تاني', () {
    expect(verifier.check(trial['payload'] as String, trial['sig'] as String, device), isNotNull);
    final forged = (trial['payload'] as String).replaceFirst('|trial|', '|lifetime|');
    expect(verifier.check(forged, trial['sig'] as String, device), isNull);
    expect(verifier.check(trial['payload'] as String, trial['sig'] as String, 'ZZZZ-ZZZZ-ZZZZ'), isNull);
    final fx2 = jsonDecode(File('test/fixtures/license_fixture.json').readAsStringSync()) as Map<String, dynamic>;
    expect(LicenseVerifier.fromJwk(fx2['n'] as String).verify(fx2['payload'] as String, fx2['sig'] as String), isTrue);
    expect(verifier.verify(fx2['payload'] as String, fx2['sig'] as String), isFalse, reason: 'مفتاح مختلف');
  });

  /// DirectBilling بجهاز معروف كوده = device من الملف.
  DirectBilling make({
    required Map<String, dynamic>? response,
    DateTime? now,
    DateTime? buildDate,
    MemStore? store,
  }) {
    final client = MockClient((req) async {
      expect(req.url.queryParameters['device'], device);
      if (response == null) throw const SocketException('offline');
      return http.Response.bytes(utf8.encode(jsonEncode(response)), 200);
    });
    final b = DirectBilling(
      serverUrl: 'https://script.google.com/macros/s/X/exec',
      verifier: verifier,
      buildDate: buildDate,
      deviceIds: FixedDevice('test-android-id'),
      store: store ?? MemStore(),
      client: client,
      clock: () => now ?? trialLic.issuedAt,
    );
    return b;
  }

  test('أول تشغيل من غير نت: مقفول ومحتاج إنترنت', () async {
    final b = make(response: null);
    await b.init();
    expect(b.lockReason, LockReason.needsInternet);
    expect(b.isPremium, isFalse);
  });

  test('التجربة شغالة، وبعدها بتقفل، وبتفضل محفوظة أوفلاين', () async {
    final store = MemStore();
    final b = make(response: {...trial, 'now': trialLic.issuedAt.millisecondsSinceEpoch}, store: store);
    await b.init();
    expect(b.isPremium, isTrue);
    expect(b.inTrial, isTrue);

    final offline = make(response: null, store: store, now: trialLic.issuedAt.add(const Duration(days: 3)));
    await offline.init();
    expect(offline.isPremium, isTrue, reason: 'الترخيص المحفوظ يكفي من غير نت');

    final later = make(response: null, store: store, now: trialLic.expiresAt!.add(const Duration(minutes: 1)));
    await later.init();
    expect(later.lockReason, LockReason.trialEnded);
  });

  test('إرجاع تاريخ الموبايل لورا مش بيفتح التطبيق', () async {
    final store = MemStore()..seen = trialLic.expiresAt!.add(const Duration(days: 2)).millisecondsSinceEpoch;
    store.lic = {'payload': trial['payload'] as String, 'sig': trial['sig'] as String};
    final b = make(response: null, store: store, now: trialLic.issuedAt.add(const Duration(days: 1)));
    await b.init();
    expect(b.lockReason, LockReason.clockChanged);
  });

  test('الشراء مرة واحدة بيغطي النسخ القديمة بس', () async {
    final l = License.tryParse(lifetime['payload'] as String, lifetime['sig'] as String)!;
    final old = make(response: lifetime, now: l.issuedAt.add(const Duration(days: 900)), buildDate: l.updatesUntil.subtract(const Duration(days: 1)));
    await old.init();
    expect(old.isPremium, isTrue, reason: 'من غير انتهاء');

    final newer = make(response: lifetime, now: l.issuedAt, buildDate: l.updatesUntil.add(const Duration(days: 30)));
    await newer.init();
    expect(newer.lockReason, LockReason.updateNotCovered);
  });

  test('السيرفر يقدر يوقف الجهاز، والأسعار بتيجي من الشيت', () async {
    final b = make(response: {
      'status': 'revoked',
      'now': trialLic.issuedAt.millisecondsSinceEpoch,
      'config': {
        'instapay': 'ahmed@instapay',
        'plans': [
          {'id': 'annual', 'title': 'تجديد سنوي', 'price': 75, 'note': ''},
        ],
      },
    });
    await b.init();
    expect(b.lockReason, LockReason.revoked);
    expect(b.directPlans.single.price, 75);
    expect(b.instapay, 'ahmed@instapay');
    expect(b.purchaseUri('annual').queryParameters, {'device': device, 'plan': 'annual'});
  });

  testWidgets('شاشة القفل بتظهر بكود الجهاز والباقات، والتفعيل بيفتح التطبيق', (tester) async {
    tester.view.physicalSize = const Size(900, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final expired = trialLic.expiresAt!.add(const Duration(days: 1));
    Map<String, dynamic> resp = {...trial, 'now': expired.millisecondsSinceEpoch};
    late AppState state;
    late DirectBilling b;
    await tester.runAsync(() async {
      await initializeDateFormatting('ar');
      final client = MockClient((_) async => http.Response.bytes(utf8.encode(jsonEncode(resp)), 200));
      b = DirectBilling(
        serverUrl: 'https://x/exec',
        verifier: verifier,
        deviceIds: FixedDevice('test-android-id'),
        store: MemStore(),
        client: client,
        clock: () => expired,
      );
      await b.init();
      final db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      state = AppState(FinanceRepository(db), billing: b);
      await state.init();
    });
    await tester.pumpWidget(ChangeNotifierProvider.value(value: state, child: const WallitApp()));
    await tester.pumpAndSettle();
    expect(find.text('خلصت التجربة المجانية'), findsOneWidget);
    expect(find.text(device), findsOneWidget);
    expect(find.text('E£ 400'), findsOneWidget);
    expect(find.byTooltip('حركة جديدة'), findsNothing, reason: 'التطبيق مقفول');

    // صاحب التطبيق وافق: السيرفر بيرجع ترخيص مدى الحياة
    resp = lifetime;
    await tester.tap(find.text('تحقق من التفعيل'));
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(find.byTooltip('حركة جديدة'), findsOneWidget);
  });
}


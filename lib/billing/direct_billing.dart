import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'billing.dart';
import 'license.dart';

/// سبب قفل التطبيق في نسخة البيع المباشر.
enum LockReason { none, needsInternet, trialEnded, subscriptionEnded, updateNotCovered, clockChanged, revoked }

/// باقة من إعدادات السكريبت (الأسعار تتغير من الشيت من غير تحديث التطبيق).
class DirectPlan {
  final String id; // lifetime | annual | renewal
  final String title;
  final int price;
  final String note;
  const DirectPlan(this.id, this.title, this.price, this.note);
}

/// مصدر معرّف الجهاز. على أندرويد: ANDROID_ID، ثابت مع مسح التطبيق وإعادة تثبيته
/// (بيتغير بس مع ضبط المصنع أو تغيير مفتاح توقيع التطبيق).
abstract class DeviceIdSource {
  Future<String> androidId();
}

class PlatformDeviceIdSource implements DeviceIdSource {
  static const _ch = MethodChannel('wallit/device');
  @override
  Future<String> androidId() async => (await _ch.invokeMethod<String>('androidId')) ?? '';
}

/// تخزين الترخيص وآخر وقت شافه التطبيق (لكشف إرجاع ساعة الموبايل لورا).
abstract class LicenseStore {
  Future<Map<String, String>?> load();
  Future<void> save(Map<String, String> license);
  Future<int> lastSeen();
  Future<void> setLastSeen(int ms);
}

class PrefsLicenseStore implements LicenseStore {
  Future<SharedPreferences> get _p => SharedPreferences.getInstance();
  @override
  Future<Map<String, String>?> load() async {
    final p = await _p;
    final payload = p.getString('lic_payload');
    final sig = p.getString('lic_sig');
    return payload == null || sig == null ? null : {'payload': payload, 'sig': sig};
  }

  @override
  Future<void> save(Map<String, String> l) async {
    final p = await _p;
    await p.setString('lic_payload', l['payload']!);
    await p.setString('lic_sig', l['sig']!);
  }

  @override
  Future<int> lastSeen() async => (await _p).getInt('lic_last_seen') ?? 0;
  @override
  Future<void> setLastSeen(int ms) async => (await _p).setInt('lic_last_seen', ms);
}

/// البيع المباشر خارج المتاجر: التجربة والترخيص من سكريبت Google Sheet، والدفع بـ InstaPay.
///
/// - أول تشغيل بالإنترنت: السيرفر يسجل الجهاز ويبدأ التجربة 7 أيام (مرة واحدة لكل جهاز).
/// - الترخيص موقّع RSA ومربوط بكود الجهاز، فلو اتنسخ لجهاز تاني مش بيشتغل.
/// - التطبيق يشتغل أوفلاين بالترخيص المحفوظ، ويحدّثه كل ما يفتح وفيه إنترنت.
class DirectBilling extends Billing {
  DirectBilling({
    required this.serverUrl,
    required this.verifier,
    this.buildDate,
    DeviceIdSource? deviceIds,
    LicenseStore? store,
    http.Client? client,
    DateTime Function()? clock,
  })  : _deviceIds = deviceIds ?? PlatformDeviceIdSource(),
        _store = store ?? PrefsLicenseStore(),
        _client = client ?? http.Client(),
        _clock = clock ?? DateTime.now;

  final String serverUrl;
  final LicenseVerifier verifier;
  final DateTime? buildDate;
  final DeviceIdSource _deviceIds;
  final LicenseStore _store;
  final http.Client _client;
  final DateTime Function() _clock;

  String deviceCode = '';
  License? license;
  bool revoked = false;
  bool _clockChanged = false;
  bool _everReachedServer = false;
  List<DirectPlan> directPlans = const [
    DirectPlan('lifetime', 'شراء مرة واحدة', 400, 'النسخة الحالية للأبد، من غير تحديثات أو دعم'),
    DirectPlan('annual', 'اشتراك سنوي', 200, 'سنة كاملة مع كل التحديثات، والتجديد 75 جنيه في السنة'),
  ];
  String instapay = '';

  LockReason get lockReason {
    if (revoked) return LockReason.revoked;
    final l = license;
    if (l == null) return LockReason.needsInternet;
    if (_clockChanged) return LockReason.clockChanged;
    if (!l.activeAt(_clock())) return l.isTrial ? LockReason.trialEnded : LockReason.subscriptionEnded;
    if (!l.coversBuild(buildDate)) return LockReason.updateNotCovered;
    return LockReason.none;
  }

  @override
  bool get isPremium => lockReason == LockReason.none;

  @override
  bool get inTrial => license?.isTrial ?? false;

  @override
  DateTime? get expiresAt => license?.expiresAt;

  bool get everReachedServer => _everReachedServer;

  @override
  Future<void> init() async {
    deviceCode = deviceCodeFrom(await _deviceIds.androidId());
    await reloadSaved();
    await refresh();
  }

  /// يقرأ الترخيص المحفوظ ويتحقق منه (من غير إنترنت).
  Future<void> reloadSaved() async {
    final saved = await _store.load();
    license = saved == null ? null : verifier.check(saved['payload']!, saved['sig']!, deviceCode);
    await _checkClock(null);
    notifyListeners();
  }

  Future<void> _checkClock(int? serverNow) async {
    final now = _clock().millisecondsSinceEpoch;
    if (serverNow != null) {
      // السيرفر هو المرجع: لو ساعة الموبايل متأخرة كتير عنه، نعتبرها متغيرة.
      _clockChanged = now < serverNow - const Duration(hours: 24).inMilliseconds;
      await _store.setLastSeen(serverNow > now ? serverNow : now);
    } else {
      final last = await _store.lastSeen();
      _clockChanged = now < last - const Duration(hours: 24).inMilliseconds;
      if (now > last) await _store.setLastSeen(now);
    }
  }

  /// يجيب أحدث ترخيص من السيرفر (ويسجل الجهاز ويبدأ التجربة لو أول مرة). يرجع false لو مفيش اتصال.
  Future<bool> refresh() async {
    if (deviceCode.isEmpty) return false;
    try {
      final uri = Uri.parse(serverUrl).replace(queryParameters: {'action': 'license', 'device': deviceCode});
      final res = await _client.get(uri).timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return false;
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      _everReachedServer = true;
      _readConfig(j['config']);
      revoked = j['status'] == 'revoked';
      final payload = j['payload'] as String?;
      final sig = j['sig'] as String?;
      if (payload != null && sig != null) {
        final l = verifier.check(payload, sig, deviceCode);
        if (l != null) {
          license = l;
          await _store.save(l.toJson());
        }
      }
      await _checkClock((j['now'] as num?)?.toInt());
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  void _readConfig(Object? c) {
    if (c is! Map) return;
    instapay = (c['instapay'] as String?) ?? instapay;
    final plans = c['plans'];
    if (plans is List) {
      directPlans = [
        for (final p in plans.whereType<Map>())
          DirectPlan('${p['id']}', '${p['title']}', (p['price'] as num).toInt(), '${p['note'] ?? ''}'),
      ];
    }
  }

  /// رابط صفحة الشراء مع كود الجهاز والخطة.
  Uri purchaseUri(String plan) =>
      Uri.parse(serverUrl).replace(queryParameters: {'device': deviceCode, 'plan': plan});

  @override
  Future<List<Plan>> plans() async => [
        for (final p in directPlans)
          Plan(id: p.id, title: p.title, priceString: '${p.price} ج.م', annual: p.id != 'lifetime'),
      ];

  @override
  Future<PurchaseOutcome> purchase(Plan plan) async {
    await launchUrl(purchaseUri(plan.id), mode: LaunchMode.externalApplication);
    return PurchaseOutcome.cancelled; // التفعيل بييجي بعد موافقتك على الإيصال
  }

  @override
  Future<bool> restore() async {
    await refresh();
    return isPremium;
  }
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// ترخيص موقّع من سكريبت Google Sheet بمفتاح RSA سري، والتطبيق يتحقق منه بالمفتاح العام.
///
/// النص الموقّع: WL1|كود الجهاز|الخطة|انتهاء التشغيل|آخر تحديث مسموح|وقت الإصدار
/// - انتهاء التشغيل = 0 يعني بلا انتهاء (الشراء مرة واحدة).
/// - آخر تحديث مسموح: أي نسخة تطبيق اتبنت بعده لا يغطيها الترخيص.
class License {
  final String device;
  final String plan; // trial | annual | lifetime | none
  final DateTime? expiresAt;
  final DateTime updatesUntil;
  final DateTime issuedAt;
  final String payload;
  final String signature;

  const License({
    required this.device,
    required this.plan,
    required this.expiresAt,
    required this.updatesUntil,
    required this.issuedAt,
    required this.payload,
    required this.signature,
  });

  bool get isTrial => plan == 'trial';
  bool get isLifetime => plan == 'lifetime';

  bool activeAt(DateTime now) => expiresAt == null || now.isBefore(expiresAt!);

  /// هل الترخيص يغطي نسخة التطبيق المبنية في [buildDate].
  bool coversBuild(DateTime? buildDate) => buildDate == null || !buildDate.isAfter(updatesUntil);

  static License? tryParse(String payload, String signature) {
    final p = payload.split('|');
    if (p.length != 6 || p[0] != 'WL1') return null;
    final exp = int.tryParse(p[3]);
    final upd = int.tryParse(p[4]);
    final iss = int.tryParse(p[5]);
    if (exp == null || upd == null || iss == null) return null;
    DateTime ms(int v) => DateTime.fromMillisecondsSinceEpoch(v);
    return License(
      device: p[1],
      plan: p[2],
      expiresAt: exp == 0 ? null : ms(exp),
      updatesUntil: ms(upd),
      issuedAt: ms(iss),
      payload: payload,
      signature: signature,
    );
  }

  Map<String, String> toJson() => {'payload': payload, 'sig': signature};
}

/// يتحقق من توقيع RSA-SHA256 (PKCS#1 v1.5)، نفس اللي بيطلعه Utilities.computeRsaSha256Signature في Apps Script.
class LicenseVerifier {
  LicenseVerifier(this._key);

  /// من المفتاح العام بصيغة JWK: n و e بترميز base64url.
  factory LicenseVerifier.fromJwk(String n, {String e = 'AQAB'}) =>
      LicenseVerifier(RSAPublicKey(_b64uInt(n), _b64uInt(e)));

  final RSAPublicKey _key;

  static BigInt _b64uInt(String s) {
    final bytes = base64Url.decode(base64Url.normalize(s));
    var r = BigInt.zero;
    for (final b in bytes) {
      r = (r << 8) | BigInt.from(b);
    }
    return r;
  }

  bool verify(String payload, String signatureB64) {
    try {
      final sig = base64.decode(base64.normalize(signatureB64.replaceAll('-', '+').replaceAll('_', '/')));
      final signer = RSASigner(SHA256Digest(), '0609608648016503040201')
        ..init(false, PublicKeyParameter<RSAPublicKey>(_key));
      return signer.verifySignature(Uint8List.fromList(utf8.encode(payload)), RSASignature(sig));
    } catch (_) {
      return false;
    }
  }

  /// يرجع الترخيص لو التوقيع سليم ولنفس الجهاز، وإلا null.
  License? check(String payload, String signature, String device) {
    if (!verify(payload, signature)) return null;
    final l = License.tryParse(payload, signature);
    if (l == null || l.device != device) return null;
    return l;
  }
}

/// كود الجهاز اللي بيظهر للمستخدم: SHA-256 لمعرّف أندرويد، 12 حرف مقسمة 4-4-4.
String deviceCodeFrom(String androidId) {
  final h = SHA256Digest().process(Uint8List.fromList(utf8.encode('wallit:$androidId')));
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // بدون حروف ملخبطة زي O و 0 و I و 1
  var bits = 0, value = 0;
  final out = StringBuffer();
  for (final b in h) {
    value = (value << 8) | b;
    bits += 8;
    while (bits >= 5 && out.length < 12) {
      out.write(alphabet[(value >> (bits - 5)) & 31]);
      bits -= 5;
    }
    if (out.length >= 12) break;
  }
  final s = out.toString();
  return '${s.substring(0, 4)}-${s.substring(4, 8)}-${s.substring(8, 12)}';
}

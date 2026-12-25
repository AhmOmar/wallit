import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import 'bank_sms_parser.dart';

/// قراءة رسايل البنوك من صندوق الوارد على أندرويد (قناة wallit/sms في MainActivity).
/// متاحة في نسخ البيع المباشر والشخصية. نسخة Google Play وآيفون مفيهاش الصلاحية دي.
class SmsInbox {
  static const _ch = MethodChannel('wallit/sms');

  /// أول مرة بنقرا رسايل آخر [firstScanDays] يوم.
  static const firstScanDays = 45;

  static Future<({bool supported, bool granted})> status() async {
    if (kIsWeb || !Platform.isAndroid) return (supported: false, granted: false);
    try {
      final m = await _ch.invokeMapMethod<String, Object?>('status');
      return (supported: m?['supported'] == true, granted: m?['granted'] == true);
    } on MissingPluginException {
      return (supported: false, granted: false);
    }
  }

  static Future<bool> requestPermission() async => (await _ch.invokeMethod<bool>('requestPermission')) ?? false;

  static Future<List<RawSms>> read({required DateTime since}) async {
    final list = await _ch.invokeListMethod<Map<Object?, Object?>>('inbox', {'since': since.millisecondsSinceEpoch});
    return [
      for (final m in list ?? const <Map<Object?, Object?>>[])
        RawSms(m['sender'] as String, m['body'] as String, DateTime.fromMillisecondsSinceEpoch((m['date'] as num).toInt())),
    ];
  }
}

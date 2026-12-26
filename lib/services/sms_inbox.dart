import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import 'bank_sms_parser.dart';

/// حالة مصادر العمليات على الموبايل.
class SourcesStatus {
  const SourcesStatus({
    this.android = false,
    this.smsSupported = false,
    this.smsGranted = false,
    this.smsBlocked = false,
    this.notifications = false,
    this.sdk = 0,
    this.manufacturer = '',
  });

  /// أندرويد بس (آيفون مفيهوش ولا رسايل ولا إشعارات تطبيقات تانية).
  final bool android;

  /// النسخة فيها صلاحية قراءة الرسايل (نسخة Google Play مفيهاش).
  final bool smsSupported;
  final bool smsGranted;

  /// أندرويد رفض الصلاحية من غير ما يسأل: لازم تتفتح من إعدادات التطبيق.
  final bool smsBlocked;

  /// قراءة إشعارات التطبيقات (InstaPay والمحافظ والبنوك) مفعّلة.
  final bool notifications;
  final int sdk;
  final String manufacturer;

  bool get anySource => smsGranted || notifications;
  bool get isXiaomi => RegExp('xiaomi|redmi|poco').hasMatch(manufacturer);
}

/// قراءة رسايل البنوك من صندوق الوارد، وإشعارات التطبيقات المالية، على أندرويد (قناة wallit/sms في MainActivity).
/// الرسايل في نسخ البيع المباشر والشخصية بس، والإشعارات في كل نسخ أندرويد.
class SmsInbox {
  static const _ch = MethodChannel('wallit/sms');

  static Future<SourcesStatus> status() async {
    if (kIsWeb || !Platform.isAndroid) return const SourcesStatus();
    try {
      final m = await _ch.invokeMapMethod<String, Object?>('status') ?? const {};
      return SourcesStatus(
        android: true,
        smsSupported: m['supported'] == true,
        smsGranted: m['granted'] == true,
        smsBlocked: m['blocked'] == true,
        notifications: m['notifications'] == true,
        sdk: (m['sdk'] as num?)?.toInt() ?? 0,
        manufacturer: (m['manufacturer'] as String?) ?? '',
      );
    } on MissingPluginException {
      return const SourcesStatus();
    }
  }

  static Future<bool> requestPermission() async => (await _ch.invokeMethod<bool>('requestPermission')) ?? false;

  static Future<void> openAppSettings() => _ch.invokeMethod('openAppSettings');

  static Future<void> openNotificationSettings() => _ch.invokeMethod('openNotificationSettings');

  /// الرسايل والإشعارات من [since] حسب المصادر المفعّلة.
  static Future<List<RawSms>> read({required DateTime since}) async {
    final st = await status();
    final args = {'since': since.millisecondsSinceEpoch};
    return [
      if (st.smsGranted) ..._parse(await _ch.invokeListMethod<Map<Object?, Object?>>('inbox', args)),
      if (st.notifications) ..._parse(await _ch.invokeListMethod<Map<Object?, Object?>>('notifications', args)),
    ];
  }

  static List<RawSms> _parse(List<Map<Object?, Object?>>? list) => [
        for (final m in list ?? const <Map<Object?, Object?>>[])
          RawSms(m['sender'] as String, m['body'] as String, DateTime.fromMillisecondsSinceEpoch((m['date'] as num).toInt())),
      ];
}

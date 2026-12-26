import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';

/// تكرار النسخ التلقائي.
enum BackupFrequency { daily, weekly, monthly }

/// أيام الأسبوع بترقيم أندرويد (1 = الأحد ... 7 = السبت).
const backupWeekdays = <int, String>{
  7: 'السبت',
  1: 'الأحد',
  2: 'الاثنين',
  3: 'الثلاثاء',
  4: 'الأربعاء',
  5: 'الخميس',
  6: 'الجمعة',
};

/// إعدادات وحالة النسخ الاحتياطي التلقائي على Google Drive (محفوظة في أندرويد عشان تشتغل في الخلفية).
class AutoBackupConfig {
  const AutoBackupConfig({
    this.enabled = false,
    this.account,
    this.folderName = 'WaLLIt Backups',
    this.frequency = BackupFrequency.weekly,
    this.weekday = 6,
    this.dayOfMonth = 1,
    this.keep = 10,
    this.lastRun,
    this.lastFile,
    this.lastError,
    this.nextRun,
  });

  final bool enabled;
  /// إيميل حساب جوجل المربوط، أو null لو مش مربوط.
  final String? account;

  /// اسم الفولدر على Drive.
  final String folderName;
  final BackupFrequency frequency;
  final int weekday;
  final int dayOfMonth;
  final int keep;
  final DateTime? lastRun;
  final String? lastFile;
  final String? lastError;
  final DateTime? nextRun;

  bool get connected => account != null;

  static DateTime? _date(Object? ms) => ms is int ? DateTime.fromMillisecondsSinceEpoch(ms) : null;

  factory AutoBackupConfig.fromMap(Map<Object?, Object?> m) => AutoBackupConfig(
        enabled: m['enabled'] == true,
        account: m['account'] as String?,
        folderName: (m['folderName'] as String?) ?? 'WaLLIt Backups',
        frequency: BackupFrequency.values.firstWhere((f) => f.name == m['frequency'],
            orElse: () => BackupFrequency.weekly),
        weekday: (m['weekday'] as int?) ?? 6,
        dayOfMonth: (m['dayOfMonth'] as int?) ?? 1,
        keep: (m['keep'] as int?) ?? 10,
        lastRun: _date(m['lastRun']),
        lastFile: m['lastFile'] as String?,
        lastError: m['lastError'] as String?,
        nextRun: _date(m['nextRun']),
      );

  /// وصف قصير للجدول: "كل جمعة"، "يوم 5 من كل شهر"...
  String get scheduleLabel => switch (frequency) {
        BackupFrequency.daily => tr('كل يوم'),
        BackupFrequency.weekly => tr('كل أسبوع يوم {0}', [tr(backupWeekdays[weekday] ?? '')]),
        BackupFrequency.monthly => tr('يوم {0} من كل شهر', [dayOfMonth]),
      };
}

/// رسالة الخطأ اللي جاية من أندرويد.
class AutoBackupException implements Exception {
  AutoBackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// واجهة النسخ التلقائي. متاح على أندرويد بس.
class AutoBackup {
  static const _ch = MethodChannel('wallit/backup');

  static bool get supported => !kIsWeb && Platform.isAndroid;

  static AutoBackupConfig _parse(Object? r) =>
      r is Map ? AutoBackupConfig.fromMap(r) : const AutoBackupConfig();

  static Future<AutoBackupConfig> config() async => _parse(await _ch.invokeMethod('config'));

  /// يحدّث الإعدادات (القيم الـ null متتغيرش).
  static Future<AutoBackupConfig> update({
    bool? enabled,
    BackupFrequency? frequency,
    int? weekday,
    int? dayOfMonth,
    int? keep,
    String? dbPath,
  }) async =>
      _parse(await _ch.invokeMethod('update', {
        'enabled': ?enabled,
        'frequency': ?frequency?.name,
        'weekday': ?weekday,
        'dayOfMonth': ?dayOfMonth,
        'keep': ?keep,
        'dbPath': ?dbPath,
      }));

  /// يربط حساب جوجل (شاشة موافقة جوجل أول مرة). يرجع null لو اتلغى.
  static Future<AutoBackupConfig?> connectDrive() => _call('connectDrive').then((r) => r == null ? null : _parse(r));

  /// يفك ربط الحساب ويوقف النسخ التلقائي.
  static Future<AutoBackupConfig> disconnectDrive() async => _parse(await _call('disconnectDrive'));

  /// يرفع نسخة دلوقتي على Drive.
  static Future<AutoBackupConfig> runNow() async => _parse(await _call('runNow'));

  /// عند فتح التطبيق: يسجّل مكان قاعدة البيانات، ويعمل نسخة لو ميعادها فات.
  static Future<void> onAppStart(String dbPath) async {
    if (!supported) return;
    try {
      final c = await update(dbPath: dbPath);
      if (c.enabled) await _call('runIfDue');
    } catch (_) {
      // النسخ التلقائي مايوقفش فتح التطبيق أبداً.
    }
  }

  static Future<Object?> _call(String method) async {
    try {
      return await _ch.invokeMethod(method);
    } on PlatformException catch (e) {
      throw AutoBackupException(e.message ?? tr('تعذر إتمام العملية'));
    }
  }
}

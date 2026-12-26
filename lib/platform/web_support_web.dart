import 'dart:js_interop';

import 'package:sqflite/sqflite.dart' as sq;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// SQLite نفسها مبنية WebAssembly، والملف محفوظ في IndexedDB جوه المتصفح.
sq.DatabaseFactory get platformDatabaseFactory => databaseFactoryFfiWeb;

// الدوال دي في web/wallit_web.js.
@JS('wallitWeb.lockAvailable')
external JSPromise<JSBoolean> _lockAvailable();
@JS('wallitWeb.lockEnrolled')
external bool _lockEnrolled();
@JS('wallitWeb.lockEnroll')
external JSPromise<JSBoolean> _lockEnroll();
@JS('wallitWeb.lockUnlock')
external JSPromise<JSBoolean> _lockUnlock();
@JS('wallitWeb.offerIosInstall')
external bool _offerIosInstall();

/// قفل المتصفح: Face ID أو البصمة عن طريق WebAuthn. المفتاح بيتعمل على الجهاز نفسه.
class WebLock {
  static Future<bool> available() async => (await _lockAvailable().toDart).toDart;

  /// القفل متسجّل في المتصفح ده. من غيره مفيش حاجة نفتح بيها، زي نسخة احتياطية جاية من موبايل تاني.
  static bool get enrolled => _lockEnrolled();
  static Future<bool> enroll() async => (await _lockEnroll().toDart).toDart;
  static Future<bool> unlock() async => (await _lockUnlock().toDart).toDart;
}

/// المستخدم فاتح الموقع من متصفح آيفون ولسه مثبّتش التطبيق على الشاشة الرئيسية.
bool get shouldOfferIosInstall => _offerIosInstall();

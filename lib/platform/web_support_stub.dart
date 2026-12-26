import 'package:sqflite/sqflite.dart' as sq;

/// قاعدة البيانات الافتراضية: SQLite الموبايل.
sq.DatabaseFactory get platformDatabaseFactory => sq.databaseFactory;

/// قفل المتصفح (Face ID عن طريق WebAuthn) موجود في نسخة الويب بس.
class WebLock {
  static Future<bool> available() async => false;
  static bool get enrolled => false;
  static Future<bool> enroll() async => false;
  static Future<bool> unlock() async => false;
}

/// المستخدم فاتح الموقع من متصفح آيفون ولسه مثبّتش التطبيق على الشاشة الرئيسية.
bool get shouldOfferIosInstall => false;

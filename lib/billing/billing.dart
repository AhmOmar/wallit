import 'package:material_ui/material_ui.dart' show ChangeNotifier;

/// باقة اشتراك معروضة في شاشة الاشتراك.
class Plan {
  final String id;
  final String title;
  final String priceString;
  final bool annual;
  final int? trialDays;
  final Object? raw; // كائن المتجر الأصلي
  const Plan({
    required this.id,
    required this.title,
    required this.priceString,
    required this.annual,
    this.trialDays,
    this.raw,
  });
}

enum PurchaseOutcome { success, cancelled, failed }

/// طبقة الاشتراك. التطبيق كله يسأل [isPremium] فقط، ومصدر الحقيقة هو المتجر وخادم RevenueCat.
abstract class Billing extends ChangeNotifier {
  /// هل للمستخدم اشتراك فعّال (يشمل فترة التجربة المجانية من المتجر).
  bool get isPremium;

  /// هل المستخدم حالياً داخل التجربة المجانية.
  bool get inTrial => false;

  /// تاريخ انتهاء الاشتراك أو التجربة الحالية.
  DateTime? get expiresAt => null;

  /// هل الاشتراكات مفعلة في هذه النسخة.
  bool get available => true;

  Future<void> init();
  Future<List<Plan>> plans();
  Future<PurchaseOutcome> purchase(Plan plan);
  Future<bool> restore();
}

/// نسخة التطوير والاختبارات: كل المميزات مفتوحة.
class FreeBilling extends Billing {
  @override
  bool get isPremium => true;
  @override
  Future<void> init() async {}
  @override
  Future<List<Plan>> plans() async => const [];
  @override
  Future<PurchaseOutcome> purchase(Plan plan) async => PurchaseOutcome.success;
  @override
  Future<bool> restore() async => true;
}

/// نسخة نشر بدون مفاتيح RevenueCat: لا تفتح المميزات أبداً، حتى لا يخرج تطبيق مجاني بالخطأ.
class UnconfiguredBilling extends Billing {
  @override
  bool get isPremium => false;
  @override
  bool get available => false;
  @override
  Future<void> init() async {}
  @override
  Future<List<Plan>> plans() async => const [];
  @override
  Future<PurchaseOutcome> purchase(Plan plan) async => PurchaseOutcome.failed;
  @override
  Future<bool> restore() async => false;
}

/// يحوّل مدة ISO-8601 (مثل P1W أو P7D) لعدد أيام.
int? isoPeriodDays(String? iso) {
  if (iso == null) return null;
  final m = RegExp(r'^P(?:(\d+)Y)?(?:(\d+)M)?(?:(\d+)W)?(?:(\d+)D)?$').firstMatch(iso);
  if (m == null) return null;
  int g(int i) => int.tryParse(m.group(i) ?? '') ?? 0;
  final days = g(1) * 365 + g(2) * 30 + g(3) * 7 + g(4);
  return days == 0 ? null : days;
}

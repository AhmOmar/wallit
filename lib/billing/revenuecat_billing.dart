import 'package:flutter/services.dart' show PlatformException;
import 'package:purchases_flutter/purchases_flutter.dart';

import 'billing.dart';

/// الاشتراك عبر Google Play و App Store، والتحقق منه على خادم RevenueCat.
///
/// لماذا هذا صعب الكسر:
/// - التجربة المجانية 7 أيام عرض من المتجر نفسه على الباقة، والمتجر يسمح بها مرة واحدة لكل
///   حساب Google أو Apple ID، فمسح التطبيق أو تغيير تاريخ الهاتف لا يعيدها.
/// - كل عملية شراء يتحقق منها خادم RevenueCat مع Google/Apple، فأدوات الشراء المزيف لا تنجح.
/// - الردود موقعة (Trusted Entitlements)، وأي رد معدّل في الطريق يُرفض.
class RevenueCatBilling extends Billing {
  RevenueCatBilling(this.apiKey, {this.entitlementId = 'premium'});

  final String apiKey;
  final String entitlementId;
  CustomerInfo? _info;

  EntitlementInfo? get _ent {
    final e = _info?.entitlements.active[entitlementId];
    if (e == null || e.verification == VerificationResult.failed) return null;
    return e;
  }

  @override
  bool get isPremium => _ent != null;

  @override
  bool get inTrial => _ent?.periodType == PeriodType.trial;

  @override
  DateTime? get expiresAt {
    final s = _ent?.expirationDate;
    return s == null ? null : DateTime.tryParse(s)?.toLocal();
  }

  void _set(CustomerInfo info) {
    _info = info;
    notifyListeners();
  }

  @override
  Future<void> init() async {
    final config = PurchasesConfiguration(apiKey)
      ..entitlementVerificationMode = EntitlementVerificationMode.informational;
    await Purchases.configure(config);
    Purchases.addCustomerInfoUpdateListener(_set);
    try {
      _set(await Purchases.getCustomerInfo()); // يستخدم آخر حالة محفوظة لو مفيش إنترنت
    } on PlatformException {
      // بدون إنترنت ولا حالة محفوظة: يبقى غير مشترك حتى يتصل.
    }
  }

  @override
  Future<List<Plan>> plans() async {
    final offering = (await Purchases.getOfferings()).current;
    if (offering == null) return const [];
    return [
      for (final p in offering.availablePackages)
        Plan(
          id: p.identifier,
          title: p.storeProduct.title,
          priceString: p.storeProduct.priceString,
          annual: p.packageType == PackageType.annual,
          trialDays: _trialDays(p.storeProduct),
          raw: p,
        ),
    ]..sort((a, b) => (b.annual ? 1 : 0) - (a.annual ? 1 : 0));
  }

  static int? _trialDays(StoreProduct sp) {
    // أندرويد: مرحلة مجانية في عرض الاشتراك الافتراضي
    final free = sp.defaultOption?.freePhase?.billingPeriod?.iso8601;
    if (free != null) return isoPeriodDays(free);
    // iOS: عرض تمهيدي بسعر صفر
    final intro = sp.introductoryPrice;
    if (intro != null && intro.price == 0) return isoPeriodDays(intro.period);
    return null;
  }

  @override
  Future<PurchaseOutcome> purchase(Plan plan) async {
    try {
      final r = await Purchases.purchase(PurchaseParams.package(plan.raw! as Package));
      _set(r.customerInfo);
      return isPremium ? PurchaseOutcome.success : PurchaseOutcome.failed;
    } on PlatformException catch (e) {
      return PurchasesErrorHelper.getErrorCode(e) == PurchasesErrorCode.purchaseCancelledError
          ? PurchaseOutcome.cancelled
          : PurchaseOutcome.failed;
    }
  }

  @override
  Future<bool> restore() async {
    try {
      _set(await Purchases.restorePurchases());
    } on PlatformException {
      return false;
    }
    return isPremium;
  }
}

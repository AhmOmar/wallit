import 'package:intl/intl.dart';

/// المبالغ تُخزَّن في قاعدة البيانات كأعداد صحيحة بوحدة "الألف" (×1000)
/// لتجنب أخطاء الكسور العشرية ودعم العملات ذات 3 خانات عشرية (مثل الدينار الكويتي).
class Money {
  static const int scale = 1000;

  static int toMinor(double value) => (value * scale).round();
  static double fromMinor(int minor) => minor / scale;

  /// يحوّل نص المستخدم إلى وحدات صغرى. يقبل الأرقام العربية والفاصلة العربية.
  static int? parse(String input) {
    var s = input.trim();
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    for (var i = 0; i < arabic.length; i++) {
      s = s.replaceAll(arabic[i], '$i');
    }
    s = s.replaceAll('٫', '.').replaceAll('،', '').replaceAll(',', '');
    final v = double.tryParse(s);
    if (v == null || v < 0) return null;
    return toMinor(v);
  }

  static String format(int minor, String currencyCode, {String locale = 'ar'}) {
    final currency = Currencies.byCode(currencyCode);
    final f = NumberFormat.currency(
      locale: locale,
      symbol: currency.symbol,
      decimalDigits: currency.decimals,
    );
    return f.format(fromMinor(minor));
  }
}

class Currency {
  final String code;
  final String nameAr;
  final String symbol;
  final int decimals;
  const Currency(this.code, this.nameAr, this.symbol, this.decimals);
}

class Currencies {
  static const all = <Currency>[
    Currency('EGP', 'جنيه مصري', 'ج.م', 2),
    Currency('SAR', 'ريال سعودي', 'ر.س', 2),
    Currency('AED', 'درهم إماراتي', 'د.إ', 2),
    Currency('KWD', 'دينار كويتي', 'د.ك', 3),
    Currency('QAR', 'ريال قطري', 'ر.ق', 2),
    Currency('BHD', 'دينار بحريني', 'د.ب', 3),
    Currency('OMR', 'ريال عماني', 'ر.ع', 3),
    Currency('JOD', 'دينار أردني', 'د.أ', 3),
    Currency('MAD', 'درهم مغربي', 'د.م', 2),
    Currency('USD', 'دولار أمريكي', '\$', 2),
    Currency('EUR', 'يورو', '€', 2),
  ];

  static Currency byCode(String code) =>
      all.firstWhere((c) => c.code == code, orElse: () => all.first);
}

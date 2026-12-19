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

  /// المبلغ بالعلامة الإنجليزية الرسمية للعملة: "-E£ 1,234.50".
  /// بيتلف بعلامات اتجاه (LTR isolate) عشان علامة الناقص تفضل لازقة في المبلغ جوه النص العربي.
  /// [sign] يغيّر العلامة اللي قبل المبلغ (مثلاً '+' أو '- ')، وساعتها المبلغ نفسه بيتكتب من غير سالب.
  static String format(int minor, String currencyCode, {String? sign}) {
    final currency = Currencies.byCode(currencyCode);
    final number = NumberFormat.decimalPatternDigits(locale: 'en', decimalDigits: currency.decimals)
        .format(fromMinor(minor.abs()));
    final s = sign ?? (minor < 0 ? '-' : '');
    return '\u2066$s${currency.symbol}\u00A0$number\u2069';
  }
}

class Currency {
  final String code;
  final String nameAr;
  /// العلامة الرسمية بالإنجليزي (E£، \$، SAR...).
  final String symbol;
  final int decimals;
  const Currency(this.code, this.nameAr, this.symbol, this.decimals);
}

class Currencies {
  static const all = <Currency>[
    Currency('EGP', 'جنيه مصري', 'E£', 2),
    Currency('SAR', 'ريال سعودي', 'SAR', 2),
    Currency('AED', 'درهم إماراتي', 'AED', 2),
    Currency('KWD', 'دينار كويتي', 'KWD', 3),
    Currency('QAR', 'ريال قطري', 'QAR', 2),
    Currency('BHD', 'دينار بحريني', 'BHD', 3),
    Currency('OMR', 'ريال عماني', 'OMR', 3),
    Currency('JOD', 'دينار أردني', 'JOD', 3),
    Currency('MAD', 'درهم مغربي', 'MAD', 2),
    Currency('USD', 'دولار أمريكي', '\$', 2),
    Currency('EUR', 'يورو', '€', 2),
  ];

  static Currency byCode(String code) =>
      all.firstWhere((c) => c.code == code, orElse: () => all.first);
}

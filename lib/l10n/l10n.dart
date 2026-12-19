import 'en.dart';

/// لغة الواجهة الحالية: 'ar' أو 'en'. بتتظبط من الإعدادات أول ما التطبيق يفتح ولما المستخدم يغيّرها.
String appLang = 'ar';

bool get isEnglish => appLang == 'en';

/// locale التواريخ والأرقام (DateFormat و NumberFormat).
String get lc => appLang;

/// ترجمة نص عربي للغة الحالية. النص العربي نفسه هو المفتاح، والمتغيرات مكانها {0} و {1}...
/// لو مفيش ترجمة إنجليزي للنص، يظهر العربي زي ما هو.
String tr(String ar, [List<Object?> args = const []]) {
  var s = isEnglish ? (enStrings[ar] ?? ar) : ar;
  for (var i = 0; i < args.length; i++) {
    s = s.replaceAll('{$i}', '${args[i]}');
  }
  return s;
}

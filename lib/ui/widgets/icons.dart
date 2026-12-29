import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import 'icon_library.dart';

export 'icon_library.dart';

Map<String, String> _translated(Map<String, String> ar) => {for (final e in ar.entries) e.key: tr(e.value)};

/// يحوّل مفتاح الأيقونة المخزن في قاعدة البيانات إلى أيقونة. المفاتيح القديمة كلها موجودة في المكتبة.
IconData iconFor(String? key) => iconByKey[key] ?? Icons.category_outlined;

Map<String, String> get assetTypeNames => _translated(_assetTypeNamesAr);

const _assetTypeNamesAr = {
  'real_estate': 'عقار',
  'vehicle': 'سيارة',
  'gold': 'ذهب',
  'silver': 'فضة',
  'stocks': 'أسهم',
  'deposit': 'وديعة / شهادة',
  'crypto': 'عملات رقمية',
  'other': 'أخرى',
};

/// الجنيهات الذهب (عيار 21) حسب وزن العملة ×1000.
Map<int, String> get goldCoinNames => {
      8000: tr('جنيه ذهب'),
      4000: tr('نصف جنيه ذهب'),
      2000: tr('ربع جنيه ذهب'),
      20000: tr('2.5 جنيه ذهب'),
      40000: tr('5 جنيه ذهب'),
      80000: tr('10 جنيه ذهب'),
    };

/// "جنيه ذهب" للواحد، و"3 × جنيه ذهب" لأكتر من واحد.
String coinLabel(int coinWeight, int count) {
  final name = goldCoinNames[coinWeight] ?? tr('جنيه ذهب');
  return count == 1 ? name : '$count × $name';
}

Map<String, String> get recurrenceNames => _translated(_recurrenceNamesAr);

const _recurrenceNamesAr = {
  'once': 'مرة واحدة',
  'weekly': 'أسبوعياً',
  'monthly': 'شهرياً',
  'quarterly': 'كل 3 أشهر',
  'semiannual': 'كل 6 أشهر',
  'yearly': 'سنوياً',
};

Map<String, String> get accountTypeNames => _translated(_accountTypeNamesAr);

const _accountTypeNamesAr = {
  'cash': 'نقدي',
  'bank': 'حساب بنكي',
  'wallet': 'محفظة إلكترونية',
  'card': 'بطاقة ائتمان',
  'financing': 'تطبيقات تمويل',
  'investment': 'تطبيقات استثمار',
  'other': 'أخرى',
};

/// الأيقونة المقترحة لكل نوع حساب عند إنشائه.
const accountTypeIcons = {
  'cash': 'cash',
  'bank': 'bank',
  'wallet': 'mobile_wallet',
  'card': 'card',
  'financing': 'installments',
  'investment': 'investment',
  'other': 'coins',
};

/// شرح قصير يظهر تحت النوع في نموذج الحساب.
Map<String, String> get accountTypeHints => _translated(_accountTypeHintsAr);

const _accountTypeHintsAr = {
  'card': 'حساب دين: رصيدها مبلغ مستحق عليك ويُخصم من صافي ثروتك. كارت الخصم المباشر سجّله مع حسابه البنكي.',
  'financing': 'مثل valU وسمبل وكونتكت وغيرها من تطبيقات التقسيط. حساب دين زي بطاقة الائتمان: رصيدها مستحق عليك ويُخصم من صافي ثروتك.',
  'investment': 'مثل تطبيقات صناديق الاستثمار والأسهم. رصيدها يُضاف لصافي ثروتك.',
};


/// لون الكلام فوق [c]: غامق على الألوان الفاتحة (أصفر، بيبي بلو) وأبيض على الباقي.
Color inkOn(Color c) => c.computeLuminance() > 0.4 ? Colors.black87 : Colors.white;

/// ألوان الفئات والبنود والحسابات: الألوان العشرة الأساسية، وبعدها مشتقاتها بنفس الترتيب.
/// أخضر، أحمر، برتقالي، أزرق، لبني، رمادي، أصفر، رمادي فاتح، بيبي بلو، برجاندي.
const paletteColors = <int>[
  0xFF388E3C, 0xFFE53935, 0xFFEF6C00, 0xFF1565C0, 0xFF29B6F6, 0xFF64748B, 0xFFFBC02D, 0xFFB0BEC5, 0xFF90CAF9, 0xFF8E1B3A,
  0xFF66BB6A, 0xFFEF5350, 0xFFFFA726, 0xFF1E88E5, 0xFF4FC3F7, 0xFF78909C, 0xFFFFEE58, 0xFFCFD8DC, 0xFFBBDEFB, 0xFFA63A50,
  0xFF2E7D32, 0xFFB71C1C, 0xFFD84315, 0xFF0D47A1, 0xFF0288D1, 0xFF475569, 0xFFF9A825, 0xFF9E9E9E, 0xFF64B5F6, 0xFF6D1B2F,
];

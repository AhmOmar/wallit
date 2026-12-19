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
  'stocks': 'أسهم',
  'deposit': 'وديعة / شهادة',
  'crypto': 'عملات رقمية',
  'other': 'أخرى',
};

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


const paletteColors = <int>[
  0xFF10B981, 0xFF059669, 0xFF14B8A6, 0xFF0D9488, 0xFF06B6D4, 0xFF0EA5E9,
  0xFF3B82F6, 0xFF2563EB, 0xFF6366F1, 0xFF4F46E5, 0xFF8B5CF6, 0xFF7C3AED,
  0xFFA855F7, 0xFFD946EF, 0xFFEC4899, 0xFFDB2777, 0xFFF43F5E, 0xFFE11D48,
  0xFFEF4444, 0xFFF97316, 0xFFF59E0B, 0xFFEAB308, 0xFF84CC16, 0xFF22C55E,
  0xFF78716C, 0xFF64748B, 0xFF475569, 0xFF1E293B, 0xFF92400E, 0xFF9F1239,
];

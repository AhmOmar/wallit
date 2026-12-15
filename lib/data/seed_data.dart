/// الفئات والعناصر الافتراضية التي تُنشأ عند أول تشغيل.
/// يستطيع المستخدم تعديلها أو حذفها أو إضافة غيرها من شاشة الإعدادات.
class SeedCategory {
  final String name;
  final String icon; // مفتاح أيقونة (انظر ui/widgets/icons.dart)
  final int color; // ARGB
  final List<String> items;
  const SeedCategory(this.name, this.icon, this.color, this.items);
}

const seedIncomeCategories = <SeedCategory>[
  SeedCategory('راتب', 'salary', 0xFF2E7D32, ['راتب أساسي', 'بدلات', 'مكافآت وحوافز']),
  SeedCategory('عمل حر', 'freelance', 0xFF00897B, ['مشاريع', 'استشارات', 'عمولات']),
  SeedCategory('إيجارات', 'rent_income', 0xFF5D4037, ['إيجار عقار', 'إيجار سيارة أو معدات']),
  SeedCategory('أرباح استثمار', 'investment', 0xFF1565C0, ['أرباح أسهم', 'عوائد ودائع وشهادات', 'أرباح مشروع']),
  SeedCategory('دخل آخر', 'other', 0xFF757575, ['هدايا', 'مبالغ مستردة', 'متفرقات']),
];

const seedExpenseCategories = <SeedCategory>[
  SeedCategory('سكن', 'home', 0xFF6D4C41, ['إيجار', 'كهرباء', 'مياه', 'غاز', 'صيانة', 'رسوم خدمات']),
  SeedCategory('طعام', 'food', 0xFFEF6C00, ['بقالة وسوبرماركت', 'مطاعم', 'قهوة ووجبات خفيفة']),
  SeedCategory('مواصلات', 'transport', 0xFF1E88E5, ['وقود', 'مواصلات عامة', 'تاكسي وتطبيقات', 'صيانة السيارة', 'تأمين السيارة']),
  SeedCategory('صحة', 'health', 0xFFE53935, ['كشف طبي', 'أدوية', 'تحاليل وأشعة', 'تأمين صحي']),
  SeedCategory('تعليم', 'education', 0xFF8E24AA, ['رسوم دراسية', 'كتب وأدوات', 'دورات تدريبية']),
  SeedCategory('اتصالات', 'phone', 0xFF3949AB, ['هاتف محمول', 'إنترنت', 'اشتراكات رقمية']),
  SeedCategory('ترفيه', 'entertainment', 0xFFD81B60, ['خروجات', 'سفر ورحلات', 'هوايات']),
  SeedCategory('ملابس', 'clothes', 0xFF00ACC1, ['ملابس', 'أحذية', 'إكسسوارات']),
  SeedCategory('أقساط وديون', 'debt', 0xFF455A64, ['قسط قرض', 'بطاقة ائتمان', 'أقساط مشتريات', 'سداد دين']),
  SeedCategory('مصروف آخر', 'other', 0xFF757575, ['هدايا وتبرعات', 'متفرقات']),
];

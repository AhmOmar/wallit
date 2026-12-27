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
  SeedCategory('عمل حر', 'freelance', 0xFF29B6F6, ['مشاريع', 'استشارات', 'عمولات']),
  SeedCategory('إيجارات', 'rent_income', 0xFFEF6C00, ['إيجار عقار', 'إيجار سيارة أو معدات']),
  SeedCategory('أرباح استثمار', 'investment', 0xFF1565C0, ['أرباح أسهم', 'عوائد ودائع وشهادات', 'أرباح مشروع']),
  SeedCategory('دخل آخر', 'other', 0xFFB0BEC5, ['هدايا', 'مبالغ مستردة', 'متفرقات']),
];

const seedExpenseCategories = <SeedCategory>[
  SeedCategory('سكن', 'home', 0xFF78909C, ['إيجار', 'كهرباء', 'مياه', 'غاز', 'صيانة', 'رسوم خدمات']),
  SeedCategory('طعام', 'food', 0xFFEF6C00, ['بقالة وسوبرماركت', 'مطاعم', 'قهوة ووجبات خفيفة']),
  SeedCategory('مواصلات', 'transport', 0xFF1565C0, ['وقود', 'مواصلات عامة', 'تاكسي وتطبيقات', 'صيانة السيارة', 'تأمين السيارة']),
  SeedCategory('صحة', 'health', 0xFFE53935, ['كشف طبي', 'أدوية', 'تحاليل وأشعة', 'تأمين صحي']),
  SeedCategory('تعليم', 'education', 0xFF388E3C, ['رسوم دراسية', 'كتب وأدوات', 'دورات تدريبية']),
  SeedCategory('اتصالات', 'phone', 0xFF29B6F6, ['هاتف محمول', 'إنترنت', 'اشتراكات رقمية']),
  SeedCategory('ترفيه', 'entertainment', 0xFFFBC02D, ['خروجات', 'سفر ورحلات', 'هوايات']),
  SeedCategory('ملابس', 'clothes', 0xFF90CAF9, ['ملابس', 'أحذية', 'إكسسوارات']),
  SeedCategory('أقساط وديون', 'debt', 0xFF8E1B3A, ['قسط قرض', 'بطاقة ائتمان', 'أقساط مشتريات', 'سداد دين']),
  SeedCategory('مصروف آخر', 'other', 0xFFB0BEC5, ['هدايا وتبرعات', 'متفرقات']),
];

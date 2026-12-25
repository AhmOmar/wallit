/// تصنيف المحلات المعروفة من أول مرة، قبل ما المستخدم يأكد أي عملية منها.
/// الأسماء هنا هي أسماء الفئات والبنود الافتراضية (seed_data.dart). لو المستخدم غيّر اسم الفئة أو شالها، القاعدة مبتتطبقش.
class MerchantRules {
  static final _rules = <(RegExp, String, String)>[
    _r(r'mcdonald|kfc|hardee|pizza|burger|buffalo|restaurant|talabat|elmenus|breadfast|shawerma|مطعم|بيتزا|مشويات|طلبات',
        'طعام', 'مطاعم'),
    _r(r'starbucks|costa|cilantro|coffee|cafe|كافيه|قهوة', 'طعام', 'قهوة ووجبات خفيفة'),
    _r(r'carrefour|hyper ?one|spinneys|kazyon|\bbim\b|kheir zaman|seoudi|gourmet|oscar|fathalla|ragab|super ?market|hyper ?market|\bmarket\b|grocer|كارفور|كازيون|سوبر ?ماركت|هايبر|ماركت|بقالة',
        'طعام', 'بقالة وسوبرماركت'),
    _r(r'chill ?out|total ?energies|exxon|mobil\b|\bshell\b|watan[iy]+a|petrol|gas station|بنزين|وطنية', 'مواصلات', 'وقود'),
    _r(r'\buber|careem|\bdidi\b|in ?drive|swvl|أوبر|كريم|تاكسي', 'مواصلات', 'تاكسي وتطبيقات'),
    _r(r'pharmac|ezaby|\bseif\b|صيدلي', 'صحة', 'أدوية'),
    _r(r'alfa lab|al ?borg|mokhtabar|معمل|تحاليل|أشعة', 'صحة', 'تحاليل وأشعة'),
    _r(r'netflix|spotify|shahid|watch ?it|youtube|apple\.com/bill|\bmbc\b|osn|icloud', 'اتصالات', 'اشتراكات رقمية'),
    _r(r'vodafone|orange|etisalat|telecom egypt|فودافون|أورانج|اتصالات', 'اتصالات', 'هاتف محمول'),
    _r(r'cinema|\bvox\b|سينما', 'ترفيه', 'خروجات'),
    _r(r'booking\.com|airbnb|egypt ?air|\bhotel|فندق|مصر للطيران', 'ترفيه', 'سفر ورحلات'),
    _r(r'\bzara\b|h ?& ?m\b|waikiki|defacto|town ?team', 'ملابس', 'ملابس'),
    _r(r'electricity|كهرباء', 'سكن', 'كهرباء'),
  ];

  static (RegExp, String, String) _r(String p, String category, String item) =>
      (RegExp(p, caseSensitive: false), category, item);

  /// (الفئة، البند) لاسم محل، أو null لو مش معروف.
  static (String, String)? match(String merchant) {
    for (final (re, category, item) in _rules) {
      if (re.hasMatch(merchant)) return (category, item);
    }
    return null;
  }
}

/// قراءة رسايل البنوك وتطبيقات التمويل: المبلغ، خصم ولا إضافة، آخر 4 أرقام من الكارت، واسم المحل.
///
/// القوالب مختلفة من بنك للتاني (CIB، الأهلي، مصر، QNB...) وبتتغير، فبدل قالب ثابت لكل بنك
/// بندوّر على العناصر نفسها بكلمات مفتاحية عربي وإنجليزي. لو رسالة متقريتش صح، ضيف مثال
/// منها في test/bank_sms_test.dart وعدّل الكلمات هنا.
library;

enum SmsDirection { debit, credit }

/// رسالة زي ما اتقرت من صندوق الوارد.
class RawSms {
  const RawSms(this.sender, this.body, this.date);
  final String sender;
  final String body;
  final DateTime date;
}

class ParsedSms {
  const ParsedSms({
    required this.amount,
    required this.direction,
    this.last4,
    this.merchant,
    this.bank,
    this.currency = 'EGP',
  });

  /// المبلغ بوحدة ×1000 زي باقي التطبيق.
  final int amount;
  final SmsDirection direction;
  final String? last4;
  final String? merchant;
  final String? bank;
  final String currency;

  @override
  String toString() => 'ParsedSms($amount ${direction.name} last4=$last4 merchant=$merchant bank=$bank)';
}

class BankSmsParser {
  /// اسم البنك من اسم المرسل. اللي مش في القائمة بيتقري برضه لو شكله رسالة عملية.
  static const _senders = <String, String>{
    'cib': 'CIB',
    'nbe': 'البنك الأهلي',
    'ahly': 'البنك الأهلي',
    'alahly': 'البنك الأهلي',
    'banquemisr': 'بنك مصر',
    'bm': 'بنك مصر',
    'bankmisr': 'بنك مصر',
    'misr': 'بنك مصر',
    'qnb': 'QNB',
    'aaib': 'AAIB',
    'hsbc': 'HSBC',
    'adib': 'ADIB',
    'alexbank': 'بنك الإسكندرية',
    'bdc': 'بنك القاهرة',
    'banqueducaire': 'بنك القاهرة',
    'faisal': 'بنك فيصل',
    'cae': 'كريدي أجريكول',
    'creditagricole': 'كريدي أجريكول',
    'emiratesnbd': 'الإمارات دبي الوطني',
    'enbd': 'الإمارات دبي الوطني',
    'saib': 'SAIB',
    'instapay': 'InstaPay',
    'valu': 'valU',
    'sympl': 'Sympl',
    'contact': 'Contact',
    'souhoola': 'Souhoola',
    'aman': 'Aman',
    'forsa': 'Forsa',
    'vodafonecash': 'Vodafone Cash',
    'vfcash': 'Vodafone Cash',
  };

  static String? bankFor(String sender) {
    final key = sender.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    if (key.isEmpty) return null;
    if (_senders.containsKey(key)) return _senders[key];
    for (final e in _senders.entries) {
      if (e.key.length >= 3 && key.contains(e.key)) return e.value;
    }
    return null;
  }

  // رسايل مش عمليات: أكواد تحقق، عمليات مرفوضة، إعلانات.
  static final _ignore = RegExp(
    r'\b(otp|one[- ]time|verification|password|passcode|declined|rejected|unsuccessful|failed|insufficient|offer|promo|win)\b'
    r'|رمز التحقق|كود التفعيل|كلمة السر|كلمة المرور|الرقم السري|مرفوضة|رفض|لم تتم|غير ناجحة|عرض خاص|خصم \d+ ?%|اكسب',
    caseSensitive: false,
  );

  static const _currency = r'(?:EGP|LE|L\.E\.?|USD|EUR|SAR|AED|جم|ج\.م\.?|جنيه(?:اً|ا)?(?: مصري)?|جنية)';
  static final _amountAfterCurrency =
      RegExp('$_currency\\s*:?\\s*([0-9][0-9,]*(?:\\.[0-9]+)?)', caseSensitive: false);
  static final _amountBeforeCurrency =
      RegExp('([0-9][0-9,]*(?:\\.[0-9]+)?)\\s*$_currency', caseSensitive: false);
  static final _amountWord = RegExp(r'(?:مبلغ|amount(?: of)?)\s*:?\s*([0-9][0-9,]*(?:\.[0-9]+)?)', caseSensitive: false);

  // المبالغ اللي بعد الكلمات دي رصيد أو حد متاح، مش قيمة العملية.
  static final _balanceBefore = RegExp(
    r'(avail|balance|bal\b|limit|remaining|الرصيد|رصيد|المتاح|متاح|الحد)[^0-9]{0,25}$',
    caseSensitive: false,
  );

  static final _last4 = RegExp(
    r'(?:[*xX#•]+[-\s]?|(?:card/account|card|account|a/c|حساب|بطاقة)\s+|ending(?:\s+(?:with|in))?\s*|ends\s+with\s*|المنتهي(?:ة)?\s*(?:ب|بـ|برقم)?\s*|رقم\s*[*xX#]*\s*)([0-9]{4})(?![0-9])',
    caseSensitive: false,
  );

  static final _debit = RegExp(
    r'\b(debited|charged|purchase|purchased|spent|used|withdrawn|withdrawal|paid|payment of|pos|atm|deducted|sent|transfer(?:red)? to)\b'
    r'|\btransfer(?:red)?\b.{0,30}?\bto\b'
    r'|خصم|شراء|مشتريات|سحب|دفع|مدفوعات|تحويل (?:مبلغ )?.{0,20}(?:إلى|الى|ل)|حولت|تم تحويل',
    caseSensitive: false,
  );
  static final _credit = RegExp(
    r'\b(credited|deposit(?:ed)?|received|refund(?:ed)?|reversal|reversed|cashback|added)\b'
    r'|إيداع|ايداع|إضافة|اضافة|أضيف|اضيف|استلام|استلمت|وارد|رد مبلغ|استرداد|استرجاع|مرتجع',
    caseSensitive: false,
  );

  // ¦ = فاصل بين حقول الرسالة (البنوك بتحط مسافات كتير بين اسم المحل والمدينة).
  static const _stop =
      r'(?=\s*¦|\s+(?:on|at|in|dated|ref|has|was|is|for|using|with|بتاريخ|يوم|في|فى|الساعة|رصيد|الرصيد|المتاح|يمكنك|avail\w*|balance|بمبلغ)(?:\s|$|[.,،])'
      r'|\s*[.,،;:]\s|\s*[.,،;:]?$|\s+[0-9]{1,2}[/-])';
  static const _name = r'([A-Za-z0-9\u0600-\u06FF][A-Za-z0-9\u0600-\u06FF &.\x27*_/-]{1,40}?)';

  /// اسم المحل: بالترتيب، بعد at/لدى/...، وبعدين بعد التاريخ (خصم ... فى 29/11 المحل)، وبعدين الوصف بعد الشرطة.
  static final _merchantPatterns = [
    RegExp(r'(?:\bat\b|\bin\b|\bfrom\b|\bto\b|لدى|لدي|عند|في محل|من محل|إلى|الى)\s+' + _name + _stop, caseSensitive: false),
    RegExp(r'(?:فى|في)\s+[0-9]{1,2}/[0-9]{1,2}(?:/[0-9]{2,4})?(?:\s+[0-9]{1,2}:[0-9]{2}(?::[0-9]{2})?)?\s+' + _name + _stop,
        caseSensitive: false),
    RegExp(r'(?:^|\s)-\s+' + _name + _stop, caseSensitive: false),
  ];

  static String? _merchantOf(String text) {
    for (final re in _merchantPatterns) {
      for (final m in re.allMatches(text)) {
        final v = m.group(1)!.replaceAll(RegExp(r'[\s*._-]+$'), '').trim();
        // "من حساب" أو "إلى بطاقة" مش اسم محل.
        if (RegExp(r'^(your|حساب|حسابك|حسابكم|بطاقة|بطاقتك|بطاقتكم|كارت|card|account|a/c)', caseSensitive: false).hasMatch(v) ||
            RegExp(r'^[0-9*xX# ]+$').hasMatch(v) ||
            v.length < 2) {
          continue;
        }
        return v;
      }
    }
    return null;
  }

  /// الأرقام العربية (٠-٩) والفاصلة العربية للأرقام العادية.
  static String normalize(String s) {
    const ar = '٠١٢٣٤٥٦٧٨٩';
    const fa = '۰۱۲۳۴۵۶۷۸۹';
    final b = StringBuffer();
    for (final r in s.runes) {
      final c = String.fromCharCode(r);
      final i = ar.indexOf(c);
      final j = fa.indexOf(c);
      b.write(i >= 0 ? '$i' : (j >= 0 ? '$j' : (c == '٫' ? '.' : (c == '٬' ? ',' : c))));
    }
    return b.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// زي [normalize] بس بيحافظ على السطور ويشيل الفاضي منها.
  static List<String> normalizeLines(String s) =>
      s.split(RegExp(r'\r?\n')).map(normalize).where((l) => l.isNotEmpty).toList();

  static int? _toMinor(String raw) {
    final v = double.tryParse(raw.replaceAll(',', ''));
    if (v == null || v <= 0) return null;
    return (v * 1000).round();
  }

  /// يرجّع null لو الرسالة مش عملية مالية.
  static ParsedSms? parse(String sender, String body) {
    final text = normalize(body.replaceAll(RegExp(r'[ \t]{2,}'), ' ¦ '));
    if (_ignore.hasMatch(text)) return null;

    final candidates = <({int pos, int amount})>[];
    for (final re in [_amountAfterCurrency, _amountBeforeCurrency, _amountWord]) {
      for (final m in re.allMatches(text)) {
        final before = text.substring(0, m.start);
        if (_balanceBefore.hasMatch(before)) continue;
        final v = _toMinor(m.group(1)!);
        if (v != null) candidates.add((pos: m.start, amount: v));
      }
    }
    if (candidates.isEmpty) return null;
    candidates.sort((a, b) => a.pos.compareTo(b.pos));
    final amount = candidates.first.amount;

    final d = _debit.firstMatch(text);
    final c = _credit.firstMatch(text);
    final SmsDirection direction;
    if (d == null && c == null) {
      return null;
    } else if (d == null) {
      direction = SmsDirection.credit;
    } else if (c == null) {
      direction = SmsDirection.debit;
    } else {
      direction = c.start < d.start ? SmsDirection.credit : SmsDirection.debit;
    }

    final last4 = _last4.firstMatch(text)?.group(1);
    final merchant = _merchantOf(text);
    final cur = RegExp(r'\b(USD|EUR|SAR|AED)\b', caseSensitive: false).firstMatch(text)?.group(1)?.toUpperCase();

    return ParsedSms(
      amount: amount,
      direction: direction,
      last4: last4,
      merchant: merchant,
      bank: bankFor(sender),
      currency: cur ?? 'EGP',
    );
  }
}

import 'bank_sms_parser.dart';

/// اللي اتقرا من صورة الإيصال.
class ParsedReceipt {
  const ParsedReceipt({this.amount, this.date, this.merchant});

  /// الإجمالي بوحدة ×1000.
  final int? amount;
  final DateTime? date;
  final String? merchant;

  bool get isEmpty => amount == null && date == null && merchant == null;
}

/// يطلّع الإجمالي والتاريخ واسم المحل من نص الإيصال (سطر سطر، زي ما بيطلع من قراءة الصورة).
class ReceiptParser {
  // سطور الإجمالي: الأولوية للإجمالي النهائي، مش الإجمالي قبل الضريبة.
  static final _grandTotal = RegExp(
    r'grand\s*total|net\s*(total|amount)|total\s*(due|amount|payable)|amount\s*due|to\s*pay|الإجمالي النهائي|الاجمالي النهائي|صافي|المطلوب|المستحق|الإجمالي بعد',
    caseSensitive: false,
  );
  static final _total = RegExp(r'\btotal\b|الإجمالي|الاجمالي|إجمالي|اجمالي|المجموع|الإجمالى|الاجمالى', caseSensitive: false);
  static final _notTotal = RegExp(
    r'sub\s*-?\s*total|subtotal|before|vat|tax|ضريب|خصم|discount|change|الباقي|paid|cash\s*tendered|مدفوع|items?\b|qty|عدد',
    caseSensitive: false,
  );
  static final _number = RegExp(r'(?<![0-9])([0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)(?![0-9])');
  static final _date = RegExp(r'(?<![0-9])([0-9]{1,4})[/.-]([0-9]{1,2})[/.-]([0-9]{2,4})(?![0-9])');

  static int? _minor(String s) {
    final v = double.tryParse(s.replaceAll(',', ''));
    if (v == null || v <= 0 || v > 10000000) return null;
    return (v * 1000).round();
  }

  /// أكبر رقم على السطر (أو السطر اللي بعده لو الرقم نزل تحت الكلمة).
  static int? _amountNear(List<String> lines, int i) {
    for (final j in [i, i + 1]) {
      if (j >= lines.length) break;
      final line = lines[j].replaceAll(_date, ' ');
      final nums = _number.allMatches(line).map((m) => _minor(m.group(1)!)).whereType<int>().toList();
      // رقم صحيح من غير كسور وأقل من 10 غالباً عدد أصناف مش مبلغ
      nums.removeWhere((n) => n < 1000);
      if (nums.isNotEmpty) return nums.reduce((a, b) => a > b ? a : b);
    }
    return null;
  }

  static DateTime? _parseDate(String text, DateTime today) {
    for (final m in _date.allMatches(text)) {
      var a = int.parse(m.group(1)!), b = int.parse(m.group(2)!), c = int.parse(m.group(3)!);
      int y, mo, d;
      if (m.group(1)!.length == 4) {
        y = a;
        mo = b;
        d = c;
      } else {
        // مصر: يوم/شهر/سنة. لو الأول أكبر من 12 يبقى أكيد يوم، ولو التاني أكبر من 12 يبقى الصيغة أمريكي.
        d = a;
        mo = b;
        if (b > 12 && a <= 12) {
          d = b;
          mo = a;
        }
        y = c < 100 ? 2000 + c : c;
      }
      if (mo < 1 || mo > 12 || d < 1 || d > 31) continue;
      final dt = DateTime(y, mo, d);
      if (dt.month != mo) continue;
      if (dt.isAfter(today.add(const Duration(days: 1))) || dt.isBefore(DateTime(today.year - 2))) continue;
      return dt;
    }
    return null;
  }

  static ParsedReceipt parse(String rawText, {DateTime? today}) {
    final now = today ?? DateTime.now();
    final lines = BankSmsParser.normalizeLines(rawText);

    int? amount;
    for (final re in [_grandTotal, _total]) {
      for (var i = lines.length - 1; i >= 0 && amount == null; i--) {
        if (re.hasMatch(lines[i]) && !(re == _total && _notTotal.hasMatch(lines[i]))) {
          amount = _amountNear(lines, i);
        }
      }
      if (amount != null) break;
    }
    // من غير كلمة إجمالي: أكبر مبلغ بكسور في الإيصال.
    amount ??= lines
        .expand((l) => RegExp(r'[0-9][0-9,]*\.[0-9]{2}(?![0-9])').allMatches(l.replaceAll(_date, ' ')))
        .map((m) => _minor(m.group(0)!))
        .whereType<int>()
        .fold<int?>(null, (a, b) => a == null || b > a ? b : a);

    String? merchant;
    for (final l in lines.take(4)) {
      final letters = RegExp(r'[A-Za-z\u0600-\u06FF]').allMatches(l).length;
      if (letters < 3) continue;
      if (RegExp(r'tax|vat|invoice|receipt|فاتورة|ضريبي|tel|phone|تليفون|www|http|@', caseSensitive: false).hasMatch(l)) {
        continue;
      }
      merchant = l.length > 40 ? l.substring(0, 40).trim() : l;
      break;
    }

    return ParsedReceipt(amount: amount, date: _parseDate(lines.join('\n'), now), merchant: merchant);
  }
}

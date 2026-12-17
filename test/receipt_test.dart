import 'package:flutter_test/flutter_test.dart';
import 'package:wallit/services/receipt_parser.dart';

void main() {
  final today = DateTime(2026, 12, 17);

  test('إيصال سوبرماركت: الإجمالي النهائي مش قبل الضريبة', () {
    const text = '''
CARREFOUR CITY CENTRE
Tax Reg: 123-456-789
Date: 14/12/2026 19:42
MILK 1L        2   64.00
BREAD          1   15.50
SUBTOTAL           79.50
VAT 14%            11.13
TOTAL              90.63
CASH              100.00
CHANGE              9.37
''';
    final r = ReceiptParser.parse(text, today: today);
    expect(r.amount, 90630);
    expect(r.date, DateTime(2026, 12, 14));
    expect(r.merchant, 'CARREFOUR CITY CENTRE');
  });

  test('إيصال عربي بأرقام عربية والمبلغ في السطر اللي بعد الكلمة', () {
    const text = '''
صيدلية العزبي
فاتورة ضريبية
التاريخ ٠٥/١٢/٢٠٢٦
بانادول اكسترا   ٤٥٫٠٠
الإجمالي
١٬٢٥٠٫٥٠ ج.م
''';
    final r = ReceiptParser.parse(text, today: today);
    expect(r.amount, 1250500);
    expect(r.date, DateTime(2026, 12, 5));
    expect(r.merchant, 'صيدلية العزبي');
  });

  test('Grand total له الأولوية، والتاريخ بالسنة الأول', () {
    const text = '''
Starbucks Coffee
2026-11-30 08:15
Latte            95.00
Total            95.00
Service 12%      11.40
Grand Total     106.40
''';
    final r = ReceiptParser.parse(text, today: today);
    expect(r.amount, 106400);
    expect(r.date, DateTime(2026, 11, 30));
  });

  test('من غير كلمة إجمالي ياخد أكبر مبلغ، والنص الفاضي مفيهوش حاجة', () {
    expect(ReceiptParser.parse('Shop\n12.00\n250.75\n3.10', today: today).amount, 250750);
    expect(ReceiptParser.parse('', today: today).isEmpty, isTrue);
  });
}

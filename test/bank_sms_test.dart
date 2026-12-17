import 'package:flutter_test/flutter_test.dart';
import 'package:wallit/services/bank_sms_parser.dart';

/// أمثلة بصيغ رسايل البنوك المصرية (الأرقام وهمية).
void main() {
  ParsedSms p(String sender, String body) => BankSmsParser.parse(sender, body)!;

  test('CIB: كارت ائتمان بالإنجليزي مع الحد المتاح', () {
    final r = p('CIB', 'Your credit card ending with 4321 was charged for EGP 1,250.50 at CARREFOUR MAADI on 15/03/26 at 14:22. Available limit EGP 38,749.50');
    expect(r.amount, 1250500);
    expect(r.direction, SmsDirection.debit);
    expect(r.last4, '4321');
    expect(r.merchant, 'CARREFOUR MAADI');
    expect(r.bank, 'CIB');
  });

  test('الأهلي: خصم بالعربي من بطاقة مخفية', () {
    final r = p('NBE', 'تم خصم مبلغ 350.00 جم من بطاقتكم رقم ****7788 لدى UBER TRIP بتاريخ 12/03/2026 الرصيد المتاح 4,000.00 جم');
    expect(r.amount, 350000);
    expect(r.direction, SmsDirection.debit);
    expect(r.last4, '7788');
    expect(r.merchant, 'UBER TRIP');
    expect(r.bank, 'البنك الأهلي');
  });

  test('بنك مصر: إيداع في الحساب بأرقام عربية', () {
    final r = p('BanqueMisr', 'عميلنا العزيز تم إيداع مبلغ ١٥٬٠٠٠٫٠٠ جنيه مصري في حسابكم رقم ***5566 يوم ٢٥/٠٣');
    expect(r.amount, 15000000);
    expect(r.direction, SmsDirection.credit);
    expect(r.last4, '5566');
    expect(r.bank, 'بنك مصر');
  });

  test('QNB: عملية شراء بالكارت', () {
    final r = p('QNB', 'Purchase transaction of EGP 89.99 using card XXXX1122 at TALABAT on 01-04-2026. Avail Bal EGP 2,310.01');
    expect(r.amount, 89990);
    expect(r.last4, '1122');
    expect(r.merchant, 'TALABAT');
    expect(r.direction, SmsDirection.debit);
  });

  test('استرداد مبلغ لكارت', () {
    final r = p('CIB', 'A refund of EGP 200.00 from AMAZON EG has been credited to your card ending in 4321.');
    expect(r.direction, SmsDirection.credit);
    expect(r.amount, 200000);
    expect(r.merchant, 'AMAZON EG');
    expect(r.last4, '4321');
  });

  test('valU: شراء بالتقسيط', () {
    final r = p('valU', "You've purchased with valU for EGP 12,000 at B.TECH. First installment due 05/05/2026.");
    expect(r.amount, 12000000);
    expect(r.direction, SmsDirection.debit);
    expect(r.merchant, 'B.TECH');
    expect(r.bank, 'valU');
  });

  test('سحب من ماكينة ATM', () {
    final r = p('AAIB', 'ATM withdrawal EGP 2000 from card *9090 at AAIB ZAMALEK ATM. Balance EGP 10,500');
    expect(r.amount, 2000000);
    expect(r.direction, SmsDirection.debit);
    expect(r.last4, '9090');
  });

  test('رسايل مش عمليات بتتجاهل', () {
    expect(BankSmsParser.parse('CIB', 'Your OTP is 123456 for EGP 500.00 purchase at NOON. Do not share it.'), isNull);
    expect(BankSmsParser.parse('NBE', 'رمز التحقق الخاص بك 4455'), isNull);
    expect(BankSmsParser.parse('CIB', 'Transaction of EGP 900 at ZARA was declined due to insufficient funds'), isNull);
    expect(BankSmsParser.parse('Vodafone', 'استمتع بخصم 20% على باقات النت'), isNull);
    expect(BankSmsParser.parse('Mom', 'هات عيش وانت جاي'), isNull);
  });

  test('اسم البنك من المرسل', () {
    expect(BankSmsParser.bankFor('CIB-EG'), 'CIB');
    expect(BankSmsParser.bankFor('NBE SMS'), 'البنك الأهلي');
    expect(BankSmsParser.bankFor('01001234567'), isNull);
  });
}

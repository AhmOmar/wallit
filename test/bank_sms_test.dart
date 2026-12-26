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

  group('صيغ رسايل حقيقية (الأرقام متغيرة)', () {
    test('عملية مرفوضة بتتجاهل', () {
      expect(
          BankSmsParser.parse('CIB',
              'Dear Customer, EGP 99 is rejected on your credit card ******1234 at MBC FZ-LLC on 17/12/2026 03:37:11. Available Balance: -6.06. For info, call 16222'),
          isNull);
    });

    test('كارت خصم مباشر: المحل من غير المدينة', () {
      final r = p('BanqueMisr',
          'Your debit card ******5566 was debited by EGP 85.50 at EL EZABY PH BM C095    CAIRO          EG. Available balance is EGP 4,321.00.');
      expect(r.amount, 85500);
      expect(r.direction, SmsDirection.debit);
      expect(r.last4, '5566');
      expect(r.merchant, 'EL EZABY PH BM C095');
    });

    test('كارت ائتمان: المبلغ لازق في العملة والمحل بعد in', () {
      final r = p('CIB',
          'Valued customer, Your credit card XXX-4321 was charged for EGP250 on 10/12/26 23:39:17 in FAWRY*PRIMOS PIZZA R. Your available limit is now 9750.');
      expect(r.amount, 250000);
      expect(r.direction, SmsDirection.debit);
      expect(r.last4, '4321');
      expect(r.merchant, 'FAWRY*PRIMOS PIZZA R');
    });

    test('آخر 4 أرقام بعد نجوم أو -xx', () {
      for (final card in ['XXX-xx4321', '****4321', '-xx4321', 'XXX-4321']) {
        expect(p('CIB', 'Your credit card $card was charged for EGP 10 in TALABAT. Your available limit is now 90.').last4, '4321',
            reason: card);
      }
    });

    test('خصم قسط من الحساب: الوصف بعد الشرطة', () {
      final r = p('BanqueMisr', 'تم خصم 1250.50جم من حساب ***7788 يوم 15/12 10:08  - قسط التأمين');
      expect(r.amount, 1250500);
      expect(r.direction, SmsDirection.debit);
      expect(r.last4, '7788');
      expect(r.merchant, 'قسط التأمين');
    });

    test('تحويل إنستاباي وارد وصادر', () {
      final inn = p('BanqueMisr',
          'Your card/account 7788 was credited by EGP500.00 on 06/12 22:21 - IPN transfer from Ahmed Essam Eid ref ab123805. For details check banki Mobile');
      expect(inn.amount, 500000);
      expect(inn.direction, SmsDirection.credit);
      expect(inn.last4, '7788');
      expect(inn.merchant, 'Ahmed Essam Eid');

      final out = p('BanqueMisr',
          'Your card/account 7788 was debited by EGP300.00on 27/11 18:18 - IPN transfer to Mohamed Ali Saad A ref 3ca5bb0e. For details check banki Mobile');
      expect(out.amount, 300000);
      expect(out.direction, SmsDirection.debit);
      expect(out.merchant, 'Mohamed Ali Saad A');
    });

    test('خصم من محل: المحل بعد التاريخ، والرصيد المتاح مش المبلغ', () {
      final r = p('BanqueMisr',
          'خصم 320.75جم من حساب ***7788 فى 29/11 ELFERGANY MARKET       CA الرصيد المتاح جم 12000.00يمكنك متابعة معاملات بطاقتك من خلال  banki Mobile');
      expect(r.amount, 320750);
      expect(r.direction, SmsDirection.debit);
      expect(r.merchant, 'ELFERGANY MARKET');
    });

    test('إضافة مرتب', () {
      final r = p('BanqueMisr', 'تم اضافة 15000.00جم إلى حساب ***7788 يوم 25/11 15:31  - تحويل مرتبات');
      expect(r.amount, 15000000);
      expect(r.direction, SmsDirection.credit);
      expect(r.merchant, 'تحويل مرتبات');
    });

    test('سحب ATM', () {
      final r = p('BanqueMisr',
          'تم خصم 2000.00جم من حساب ***7788 يوم 25/11  - سحب ATM الرصيد المتاح جم 9500.00 يمكنك متابعة معاملات بطاقتك من خلال  banki Mobile');
      expect(r.amount, 2000000);
      expect(r.direction, SmsDirection.debit);
      expect(r.merchant, 'سحب ATM');
    });
  });

  test('إشعار إنستاباي بالإنجليزي يتقري كتحويل خارج', () {
    final p = BankSmsParser.parse('InstaPay', 'InstaPay - Transfer of EGP 500.00 to ahmed@instapay was successful')!;
    expect(p.amount, 500000);
    expect(p.direction, SmsDirection.debit);
  });
}

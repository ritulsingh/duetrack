import 'package:duetrack/src/sms/bank_sms.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final d = DateTime(2026, 12, 2, 13, 45);
  BankTxn? p(String body, [String from = 'VM-HDFCBK']) => parseBankSms(from, body, d);

  test('UPI and card debits from common banks', () {
    final hdfc = p(
      'Sent Rs.250.00 From HDFC Bank A/C *1234 To SWIGGY On 02/12/26 Ref 432112345678 Not You? Call 18002586161',
    );
    expect(hdfc?.amount, 250);
    expect(hdfc?.merchant, 'Swiggy');
    expect(hdfc?.sender, 'HDFCBK');

    final card = p(
      'Spent Rs.1523 On HDFC Bank Card 8147 At AMAZON PAY INDIA On 2026-11-01:10:22:13 Not You? Call 18002586161',
    );
    expect(card?.amount, 1523);
    expect(card?.merchant, 'Amazon Pay India');

    final icici = p(
      'ICICI Bank Acct XX123 debited for Rs 499.00 on 02-Dec-26; NETFLIX credited. UPI:432112345678. Call 18002662 for dispute.',
      'AX-ICICIT-S',
    );
    expect(icici?.amount, 499);
    expect(icici?.merchant, 'Netflix');
    expect(icici?.sender, 'ICICIT');

    final sbi = p(
      'Dear UPI user A/C X1234 debited by 120.0 on date 02Dec26 trf to UBER INDIA Refno 432198765432. If not u? call 1800111109. -SBI',
      'JD-SBIUPI',
    );
    expect(sbi?.amount, 120);
    expect(sbi?.merchant, 'Uber India');

    final axis = p(
      'INR 350.00 debited A/c no. XX1234 02-12-26, 13:45:12 UPI/P2M/432112345678/ZOMATO Not you? SMS BLOCKUPI Cust ID to 919951860002 Axis Bank',
    );
    expect(axis?.amount, 350);
    expect(axis?.merchant, 'Zomato');

    final kotak = p(
      'Sent Rs.80.00 from Kotak Bank AC X1234 to chaipoint@ybl on 02-12-26.UPI Ref 432100000000. Not you, https://kotak.com/fraud',
    );
    expect(kotak?.amount, 80);
    expect(kotak?.merchant, 'chaipoint');

    final pnb = p('Rs.500.00 spent on your PNB RuPay Credit Card XX8147 at RAPIDO on 02-12-2026. Avl Lmt Rs.40000');
    expect(pnb?.amount, 500);
    expect(pnb?.merchant, 'Rapido');

    final big = p('Rs 1,25,000.50 debited from A/c XX1234 to LANDLORD on 02-12-26');
    expect(big?.amount, 125000.5);
  });

  test('ignores income, OTPs, reminders and failures', () {
    expect(p('Rs.5000.00 credited to A/c XX1234 by NEFT from ACME PVT LTD'), isNull);
    expect(p('Your a/c XX1234 is credited with INR 1,000.00 on 02-12-26'), isNull);
    expect(p('123456 is OTP for txn of INR 250.00 at AMAZON. Valid for 3 mins.'), isNull);
    expect(p('Rs 3823 will be debited from your account on 08-Dec for Zype EMI'), isNull);
    expect(p('Total amount due Rs 66,500.52, minimum due Rs 3,325 on your PNB card. Pay by 10-Dec'), isNull);
    expect(p('Txn of Rs.250 at SWIGGY declined due to insufficient balance'), isNull);
    expect(p('Refund of Rs.499 from NETFLIX credited to your card'), isNull);
    expect(p('Hi! Get 50% off on pizzas today. Order now'), isNull);
  });
}

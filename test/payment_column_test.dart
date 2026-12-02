import 'package:duetrack/src/sheets/sheet_table.dart';
import 'package:duetrack/src/sheets/spend_log.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('"Paid via" is a separate list from the category', () {
    final rows = <List<String>>[
      ['Date', 'Description', 'Paid via', 'Category', 'Amount'],
    ];
    const via = ['HDFC UPI', 'Cash', 'HDFC UPI', 'PNB Card', 'Cash', 'HDFC UPI', 'PNB Card', 'HDFC UPI'];
    const cat = ['Food', 'Travel', 'Food', 'Shopping', 'Food', 'Travel', 'Shopping', 'Food'];
    for (var i = 0; i < via.length; i++) {
      rows.add(['${i + 1} November 2026', 'Item $i', via[i], cat[i], '${100 + i}']);
    }
    final t = SheetTable.analyze(rows, const []);
    expect(t.tagColumn?.header, 'Category');
    expect(t.choiceColumns.map((c) => c.header), ['Paid via']);
  });

  test('bank SMS picks the matching payment option', () {
    const choices = ['HDFC UPI', 'PNB Card', 'Cash', 'Amazon Pay'];
    expect(choiceForSms(choices, 'HDFCBK', 'Sent Rs.250 From HDFC Bank A/C *1234 To SWIGGY UPI Ref 1'), 'HDFC UPI');
    expect(choiceForSms(choices, 'PNBSMS', 'Rs.500 spent on your PNB RuPay Credit Card at RAPIDO'), 'PNB Card');
    expect(choiceForSms(choices, 'XYZBNK', 'Something else'), isNull);
  });
}

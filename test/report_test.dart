import 'package:duetrack/src/data/models.dart';
import 'package:duetrack/src/report/month_summary.dart';
import 'package:duetrack/src/report/report_pdf.dart';
import 'package:duetrack/src/sheets/sheet_table.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('month summary and its PDF', () async {
    final t = SheetTable.analyze([
      ['Date', 'Description', 'Category', 'Amount'],
      ['1 November 2026', 'Swiggy', 'Food', '250'],
      ['3 November 2026', 'Uber', 'Travel', '180'],
      ['3 November 2026', 'Amazon', 'Shopping', '1523'],
      ['5 November 2026', 'Zomato', 'Food', '320'],
      ['5 November 2026', 'Ola', 'Travel', '0'],
      ['9 October 2026', 'Myntra', 'Shopping', '12000'],
      ['10 October 2026', 'Chai', 'Food', '0'],
      ['11 October 2026', 'Metro', 'Travel', '0'],
    ], const []);
    final ledger = Ledger(
      payments: [Payment(id: 'p', dueId: 'd', accountId: 'a', amount: 3823, paidOn: DateTime(2026, 11, 8))],
    );
    final s = buildMonthSummary(ledger, t, DateTime(2026, 11), budget: 2000);
    expect(s.spent, 2273);
    expect(s.prevSpent, 12000);
    expect(s.categories.first.key, 'Shopping');
    expect(s.categories.firstWhere((e) => e.key == 'Food').value, 570);
    expect(s.biggest.first.title, 'Amazon');
    expect(s.days, 3);
    expect(s.emiPaid, 3823);

    final pdf = await buildReportPdf(s, name: 'Test');
    expect(pdf.length, greaterThan(1000));
    expect(String.fromCharCodes(pdf.take(4)), '%PDF');
  });
}

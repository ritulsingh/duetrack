import 'package:duetrack/src/data/prepay.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('works out the rate from the loan terms', () {
    // 1,00,000 at 12% a year over 12 months has an EMI of about 8,885.
    final r = monthlyRate(principal: 100000, emi: 8884.88, count: 12);
    expect(r * 1200, closeTo(12, .01));
  });

  test('no extra changes nothing; enough extra closes the loan', () {
    final r = 0.01;
    final none = prepay(emi: 8884.88, remaining: 12, r: r, extra: 0);
    expect(none.monthsLeft, 12);
    expect(none.interestSaved, closeTo(0, 1));
    final all = prepay(emi: 8884.88, remaining: 12, r: r, extra: 200000);
    expect(all.monthsLeft, 0);
    expect(all.interestSaved, greaterThan(6000));
  });

  test('an extra EMI-sized payment ends it about a month sooner', () {
    final res = prepay(emi: 5000, remaining: 24, r: 0.015, extra: 5000);
    expect(res.monthsSaved, inInclusiveRange(1, 2));
    expect(res.interestSaved, greaterThan(0));
  });

  test('interest-free loans just get shorter', () {
    final res = prepay(emi: 1000, remaining: 10, r: 0, extra: 3000);
    expect(res.monthsLeft, 7);
    expect(res.interestSaved, 0);
  });
}

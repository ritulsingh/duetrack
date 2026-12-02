import 'package:duetrack/src/sheets/spoken.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 2, 20);

  test('amount first or last, with filler words removed', () {
    final a = parseSpoken('250 Swiggy', now: now);
    expect(a.amount, 250);
    expect(a.description, 'Swiggy');

    final b = parseSpoken('spent 1,200 rupees on Amazon earphones', now: now);
    expect(b.amount, 1200);
    expect(b.description, 'Amazon earphones');

    final c = parseSpoken('uber 180 yesterday', now: now);
    expect(c.amount, 180);
    expect(c.description, 'Uber');
    expect(c.date, DateTime(2026, 12, 1));
  });

  test('shorthand and number words', () {
    expect(parseSpoken('1.5k groceries', now: now).amount, 1500);
    expect(parseSpoken('two hundred fifty on chai', now: now).amount, 250);
    final w = parseSpoken('paid one thousand five hundred for rent', now: now);
    expect(w.amount, 1500);
    expect(w.description, 'Rent');
  });

  test('no amount is reported as missing', () {
    expect(parseSpoken('swiggy dinner', now: now).amount, isNull);
  });
}

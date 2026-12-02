import 'package:duetrack/src/sheets/category_guess.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const choices = ['Food', 'Travel', 'Shopping', 'EMI', 'Other'];

  test('common merchants map to the sheet\'s categories', () {
    expect(guessCategory('Zomato dinner', history: const [], choices: choices), 'Food');
    expect(guessCategory('Uber to office', history: const [], choices: choices), 'Travel');
    expect(guessCategory('amazon earphones', history: const [], choices: choices), 'Shopping');
    expect(guessCategory('random thing', history: const [], choices: choices), isNull);
  });

  test('your own history wins over the built-in list', () {
    final history = [(desc: 'Amazon Prime renewal', cat: 'Other'), (desc: 'Amazon Prime', cat: 'Other')];
    expect(guessCategory('amazon prime', history: history, choices: choices), 'Other');
  });

  test('matches the sheet spelling', () {
    expect(guessCategory('swiggy', history: const [], choices: const ['Food & Dining', 'Bills']), 'Food & Dining');
  });
}

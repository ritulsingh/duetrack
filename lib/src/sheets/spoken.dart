/// What was said, as an expense: "250 Swiggy", "spent two hundred on Uber
/// yesterday", "1.5k Amazon".
typedef Spoken = ({double? amount, String description, DateTime? date});

const _units = {
  'zero': 0,
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
  'ten': 10,
  'eleven': 11,
  'twelve': 12,
  'thirteen': 13,
  'fourteen': 14,
  'fifteen': 15,
  'sixteen': 16,
  'seventeen': 17,
  'eighteen': 18,
  'nineteen': 19,
  'twenty': 20,
  'thirty': 30,
  'forty': 40,
  'fifty': 50,
  'sixty': 60,
  'seventy': 70,
  'eighty': 80,
  'ninety': 90,
};
const _scales = {'hundred': 100, 'thousand': 1000, 'k': 1000, 'lakh': 100000, 'lakhs': 100000, 'lac': 100000};

const _filler = {
  'spent',
  'spend',
  'paid',
  'pay',
  'for',
  'on',
  'at',
  'to',
  'add',
  'added',
  'rupees',
  'rupee',
  'rs',
  'inr',
  'bucks',
  'today',
  'yesterday',
  'expense',
  'i',
  'the',
  'a',
  'an',
  'and',
  'of',
  'in',
  'my',
  'was',
  'it',
  'please',
};

Spoken parseSpoken(String text, {DateTime? now}) {
  final n = now ?? DateTime.now();
  var t = text.toLowerCase().replaceAll('₹', ' rs ').replaceAll(RegExp(r'[^\w\s.,]'), ' ');
  DateTime? date;
  if (RegExp(r'\byesterday\b').hasMatch(t)) date = DateTime(n.year, n.month, n.day - 1);
  if (RegExp(r'\btoday\b').hasMatch(t)) date = DateTime(n.year, n.month, n.day);

  double? amount;
  // Digits: "250", "1,250", "1.5k", "2 k", "3 thousand".
  final d = RegExp(r'(\d[\d,]*(?:\.\d+)?)\s*(k|thousand|lakh|lakhs|lac|hundred)?\b').firstMatch(t);
  if (d != null) {
    amount = double.tryParse(d.group(1)!.replaceAll(',', ''));
    if (amount != null && d.group(2) != null) amount *= _scales[d.group(2)]!;
    t = t.replaceRange(d.start, d.end, ' ');
  } else {
    // Words: "two hundred fifty", "one thousand five hundred".
    final words = t.split(RegExp(r'\s+'));
    var total = 0, current = 0, start = -1, end = -1;
    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      if (_units.containsKey(w)) {
        current += _units[w]!;
      } else if (w == 'hundred') {
        current = (current == 0 ? 1 : current) * 100;
      } else if (_scales.containsKey(w)) {
        total += (current == 0 ? 1 : current) * _scales[w]!;
        current = 0;
      } else if (w == 'and' && start >= 0) {
        continue;
      } else {
        if (start >= 0) break;
        continue;
      }
      if (start < 0) start = i;
      end = i;
    }
    if (start >= 0) {
      amount = (total + current).toDouble();
      words.removeRange(start, end + 1);
      t = words.join(' ');
    }
  }

  final desc = t
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty && !_filler.contains(w) && !RegExp(r'^[.,]+$').hasMatch(w))
      .join(' ')
      .trim();
  return (
    amount: amount == null || amount <= 0 ? null : amount,
    description: desc.isEmpty ? '' : desc[0].toUpperCase() + desc.substring(1),
    date: date,
  );
}

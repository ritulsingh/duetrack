/// Picks a category for an expense from what it was ("Zomato" → Food).
///
/// Your own history comes first: past expenses with a matching word vote
/// for their category. Common Indian merchants and words are the fallback.
/// The answer always uses a category from [choices] when there are any.
String? guessCategory(
  String description, {
  required List<({String desc, String cat})> history,
  required List<String> choices,
}) {
  final words = _words(description);
  if (words.isEmpty) return null;

  // 1. Learn from the sheet: which category did similar entries get?
  final votes = <String, double>{};
  for (final h in history) {
    if (h.cat.trim().isEmpty) continue;
    final past = _words(h.desc);
    final shared = words.where(past.contains).length;
    if (shared > 0) votes[h.cat] = (votes[h.cat] ?? 0) + shared;
  }
  if (votes.isNotEmpty) {
    final best = (votes.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
    return _fit(best, choices) ?? best;
  }

  // 2. Common words and merchants.
  for (final e in _keywords.entries) {
    if (words.any((w) => e.value.contains(w))) {
      final fit = _fit(e.key, choices);
      if (fit != null || choices.isEmpty) return fit ?? e.key;
    }
  }
  return null;
}

Set<String> _words(String s) =>
    s.toLowerCase().split(RegExp(r'[^a-z0-9]+')).where((w) => w.length >= 3 && !_stop.contains(w)).toSet();

/// The sheet's own spelling of [name] ("food" → "Food & Dining").
String? _fit(String name, List<String> choices) {
  final n = name.toLowerCase();
  return choices.where((c) => c.toLowerCase() == n).firstOrNull ??
      choices.where((c) => c.toLowerCase().contains(n) || n.contains(c.toLowerCase())).firstOrNull;
}

const _stop = {'the', 'and', 'for', 'with', 'via', 'paid', 'from', 'bought', 'payment'};

const _keywords = <String, Set<String>>{
  'EMI': {'emi', 'loan', 'repayment'},
  'Rent': {'rent', 'landlord', 'pg', 'hostel'},
  'Food': {
    'zomato',
    'swiggy',
    'food',
    'lunch',
    'dinner',
    'breakfast',
    'snack',
    'snacks',
    'tea',
    'chai',
    'coffee',
    'cafe',
    'restaurant',
    'pizza',
    'burger',
    'dominos',
    'kfc',
    'mcdonalds',
    'starbucks',
    'biryani',
    'dhaba',
    'canteen',
    'mess',
    'grocery',
    'groceries',
    'blinkit',
    'zepto',
    'instamart',
    'bigbasket',
    'milk',
    'fruits',
    'vegetables',
    'sabzi',
  },
  'Travel': {
    'uber',
    'ola',
    'rapido',
    'auto',
    'cab',
    'taxi',
    'metro',
    'bus',
    'train',
    'irctc',
    'flight',
    'indigo',
    'petrol',
    'diesel',
    'fuel',
    'toll',
    'parking',
    'fastag',
    'travel',
    'trip',
    'hotel',
    'makemytrip',
    'redbus',
  },
  'Shopping': {
    'amazon',
    'flipkart',
    'myntra',
    'ajio',
    'meesho',
    'nykaa',
    'shopping',
    'clothes',
    'shoes',
    'shirt',
    'jeans',
    'decathlon',
    'croma',
    'reliance',
    'dmart',
    'mall',
  },
  'Bills': {
    'electricity',
    'bill',
    'bills',
    'recharge',
    'jio',
    'airtel',
    'vodafone',
    'wifi',
    'broadband',
    'internet',
    'gas',
    'water',
    'dth',
    'postpaid',
    'prepaid',
    'insurance',
    'lic',
  },
  'Entertainment': {
    'netflix',
    'spotify',
    'prime',
    'hotstar',
    'youtube',
    'movie',
    'movies',
    'pvr',
    'inox',
    'bookmyshow',
    'game',
    'games',
    'steam',
    'concert',
    'party',
  },
  'Health': {'medicine', 'medicines', 'pharmacy', 'doctor', 'hospital', 'clinic', 'apollo', 'pharmeasy', 'gym', 'lab'},
  'Education': {'course', 'udemy', 'books', 'book', 'fees', 'tuition', 'exam', 'college', 'school'},
};

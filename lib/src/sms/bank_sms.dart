/// A payment found in a bank SMS.
class BankTxn {
  final String id;
  final double amount;
  final String merchant; // "" when the SMS doesn't say
  final DateTime date;
  final String sender; // "HDFCBK", "SBIUPI", …
  final String body;
  const BankTxn({
    required this.id,
    required this.amount,
    required this.merchant,
    required this.date,
    required this.sender,
    required this.body,
  });
}

final _debit = RegExp(
  r'\b(debited|spent|sent|paid|purchase|withdrawn|charged|txn of|transaction of|debit)\b',
  caseSensitive: false,
);

/// Messages that mention money but aren't money leaving your account.
final _notSpend = RegExp(
  r'\b(otp|one[ -]time password|will be (debited|deducted|charged)|is due|amount due|minimum due|total due|due date|'
  r'declined|failed|reversed|refund(ed)?|cashback|collect request|requested|auto ?pay (set|registered)|mandate)\b',
  caseSensitive: false,
);

final _amount = RegExp(r'(?:rs\.?|inr|₹)\s*([\d,]+(?:\.\d{1,2})?)', caseSensitive: false);
final _sbiAmount = RegExp(r'debited by\s*([\d,]+(?:\.\d{1,2})?)', caseSensitive: false);

final _merchantPatterns = [
  RegExp(r'upi/p2[mp]/\d+/([A-Za-z0-9 &._\-]+?)(?:\s+not\b|\s*$|/)', caseSensitive: false),
  RegExp(r';\s*([A-Za-z0-9 &._\-]+?)\s+credited', caseSensitive: false),
  RegExp(r'\bat\s+([A-Za-z0-9 &._\-*]+?)(?:\s+on\b|\.\s|,|\s+not\b|\s+ref|\s+avl|\s+txn|\s*$)', caseSensitive: false),
  RegExp(
    r'\b(?:to|trf to|towards)\s+([A-Za-z0-9 &._@\-]+?)(?:\s+on\b|\.\s|,|\s+ref|\s+upi|\s+not\b|\s+via|\s*$)',
    caseSensitive: false,
  ),
  RegExp(r'\binfo:?\s*([A-Za-z0-9 &._\-/]+?)(?:\.\s|,|\s+avl|\s*$)', caseSensitive: false),
];

/// Reads a bank SMS. Returns null unless it's money leaving your account.
BankTxn? parseBankSms(String address, String body, DateTime date) {
  if (!_debit.hasMatch(body) || _notSpend.hasMatch(body)) return null;
  // "credited to your a/c" with no debit before it is income.
  final lower = body.toLowerCase();
  final credit = lower.indexOf('credited to');
  final debit = _debit.firstMatch(body)!.start;
  if (credit >= 0 && credit < debit) return null;

  final m = _amount.firstMatch(body) ?? _sbiAmount.firstMatch(body);
  final amount = m == null ? null : double.tryParse(m.group(1)!.replaceAll(',', ''));
  if (amount == null || amount <= 0) return null;

  return BankTxn(
    id: '${date.millisecondsSinceEpoch}_${amount.toStringAsFixed(2)}',
    amount: amount,
    merchant: _merchant(body),
    date: date,
    sender: _sender(address),
    body: body,
  );
}

String _merchant(String body) {
  for (final p in _merchantPatterns) {
    for (final m in p.allMatches(body)) {
      var s = m.group(1)!.trim();
      // A UPI ID: keep the name part ("swiggy@icici" → "swiggy").
      if (s.contains('@')) s = s.split('@').first;
      s = s.replaceAll(RegExp(r'\d{6,}'), '').replaceAll(RegExp(r'[._\-*]+$'), '').trim();
      final low = s.toLowerCase();
      if (s.length < 2 || RegExp(r'^(a/?c|ac|acct|account|card|your|bank|you|xx|x\d+|\*+\d*)\b').hasMatch(low)) {
        continue;
      }
      if (RegExp(r'^\d+$').hasMatch(s)) continue;
      return _title(s.length > 32 ? s.substring(0, 32).trim() : s);
    }
  }
  return '';
}

/// "SWIGGY" → "Swiggy", "UBER INDIA" → "Uber India"; mixed case is kept.
String _title(String s) {
  if (s != s.toUpperCase()) return s;
  return s.toLowerCase().split(' ').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join(' ');
}

/// "VM-HDFCBK" → "HDFCBK", "AX-ICICIT-S" → "ICICIT".
String _sender(String address) {
  final parts = address.split('-');
  if (parts.length >= 2) return parts[1].toUpperCase();
  return address.toUpperCase();
}

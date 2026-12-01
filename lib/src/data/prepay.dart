import 'dart:math' as math;

/// What paying [extra] now does to a loan that has [remaining] EMIs of
/// [emi] left at monthly rate [r], assuming the lender keeps the EMI and
/// shortens the loan.
typedef PrepayResult = ({int monthsLeft, int monthsSaved, double interestSaved});

/// Monthly interest rate from the loan's terms. Uses the stated yearly rate
/// when there is one; otherwise works it out from the amount, EMI and count.
double monthlyRate({double? annualRate, double? principal, required double emi, required int count}) {
  if (annualRate != null && annualRate > 0) return annualRate / 1200;
  if (principal == null || principal <= 0 || count <= 0 || emi * count <= principal) return 0;
  double emiAt(double r) => principal * r * math.pow(1 + r, count) / (math.pow(1 + r, count) - 1);
  var lo = 1e-7, hi = 0.2;
  for (var i = 0; i < 80; i++) {
    final mid = (lo + hi) / 2;
    if (emiAt(mid) > emi) {
      hi = mid;
    } else {
      lo = mid;
    }
  }
  return (lo + hi) / 2;
}

/// Principal still owed: today's value of the remaining EMIs.
double balanceOf({required double emi, required int remaining, required double r}) =>
    r == 0 ? emi * remaining : emi * (1 - math.pow(1 + r, -remaining)) / r;

PrepayResult prepay({required double emi, required int remaining, required double r, required double extra}) {
  final balance = balanceOf(emi: emi, remaining: remaining, r: r);
  var b = math.max(0.0, balance - extra);
  var months = 0;
  var paid = 0.0;
  while (b > 0.5 && months < 1200) {
    b = b * (1 + r);
    final pay = math.min(emi, b);
    b -= pay;
    paid += pay;
    months++;
  }
  final before = emi * remaining;
  final after = paid + math.min(extra, balance);
  return (monthsLeft: months, monthsSaved: remaining - months, interestSaved: math.max(0, before - after));
}

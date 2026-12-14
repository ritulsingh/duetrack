import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../screens/sheets.dart';
import '../theme.dart';
import 'celebrate.dart';
import 'charts.dart';
import 'common.dart';
import 'motion.dart';

/// Your loans as a wallet of cards. The front card shows the next EMI; the
/// rest peek out below and come to the front when tapped. Tapping the front
/// card swings it aside to show what you can do with it.
class LoanWallet extends ConsumerStatefulWidget {
  final Ledger ledger;
  const LoanWallet({super.key, required this.ledger});

  @override
  ConsumerState<LoanWallet> createState() => _LoanWalletState();
}

class _LoanWalletState extends ConsumerState<LoanWallet> {
  String? _frontId;
  bool _open = false;
  int _dir = 0; // direction of the last swipe, for the slide

  /// Swipe left for the next loan, right for the previous one.
  void _step(List<Account> accounts, String frontId, int delta) {
    HapticFeedback.selectionClick();
    final i = accounts.indexWhere((a) => a.id == frontId);
    final n = accounts.length;
    setState(() {
      _dir = delta;
      _open = false;
      _frontId = accounts[(i + delta + n) % n].id;
    });
  }

  List<Account> get _accounts {
    final l = widget.ledger;
    final list = [
      for (final a in l.accounts)
        if (l.outstandingFor(a.id) > 0.5) a,
    ];
    // Soonest payment first, so the front card is what's due next.
    DateTime next(Account a) => l.duesFor(a.id).where((d) => !l.isPaid(d)).firstOrNull?.dueDate ?? DateTime(9999);
    return list..sort((a, b) => next(a).compareTo(next(b)));
  }

  void _bringToFront(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      _frontId = id;
      _open = false;
      _dir = 0;
    });
  }

  /// Celebrates when a payment clears the last of a loan, however it was
  /// paid (button, swipe or part payment).
  void _watchForPayoffs() {
    ref.listen(ledgerProvider, (prev, next) {
      final before = prev?.value;
      final after = next.value;
      if (before == null || after == null || !mounted) return;
      for (final a in after.accounts) {
        if (before.account(a.id) == null) continue;
        if (before.outstandingFor(a.id) > 0.5 && after.outstandingFor(a.id) <= 0.5) {
          final dues = after.duesFor(a.id).where((d) => d.title != 'Paid before DueTrack').toList();
          final paid = dues.fold(0.0, (s, d) => s + d.amount);
          // Let the "paid" burst finish first.
          Future.delayed(const Duration(milliseconds: 900), () {
            if (mounted) {
              showLoanClosed(context, name: a.name, paid: paid, emis: dues.length);
            }
          });
          if (_frontId == a.id) _frontId = null;
          break;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    _watchForPayoffs();
    final accounts = _accounts;
    final paidOff = widget.ledger.accounts.length - accounts.length;
    final paidLink = paidOff == 0
        ? const SizedBox.shrink()
        : Center(
            child: TextButton.icon(
              onPressed: () => context.go('/accounts'),
              icon: const Icon(Icons.emoji_events_outlined, size: 18),
              label: Text('$paidOff ${paidOff == 1 ? 'loan' : 'loans'} paid off'),
            ),
          );
    if (accounts.isEmpty) {
      return Column(
        children: [
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: Text('Every loan is paid off')),
            ),
          ),
          paidLink,
        ],
      );
    }
    final colors = lenderColors(widget.ledger);
    final front = accounts.where((a) => a.id == _frontId).firstOrNull ?? accounts.first;
    final rest = accounts.where((a) => a.id != front.id).toList();

    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final h = w / 1.62;
        return Column(
          children: [
            SizedBox(
              height: h,
              child: GestureDetector(
                onHorizontalDragEnd: accounts.length < 2
                    ? null
                    : (d) {
                        final v = d.primaryVelocity ?? 0;
                        if (v.abs() < 200) return;
                        if (_open) return setState(() => _open = false);
                        _step(accounts, front.id, v < 0 ? 1 : -1);
                      },
                child: AnimatedSwitcher(
                  duration: Motion.medium,
                  switchInCurve: Motion.curve,
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(
                      position: Tween(
                        begin: _dir == 0 ? const Offset(0, .12) : Offset(_dir * .35, 0),
                        end: Offset.zero,
                      ).animate(a),
                      child: child,
                    ),
                  ),
                  child: _FrontCard(
                    key: ValueKey(front.id),
                    ledger: widget.ledger,
                    account: front,
                    color: colors[front.id]!,
                    open: _open,
                    width: w,
                    height: h,
                    onToggle: () {
                      HapticFeedback.lightImpact();
                      setState(() => _open = !_open);
                    },
                  ),
                ),
              ),
            ),
            if (accounts.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final a in accounts)
                      GestureDetector(
                        onTap: () => _bringToFront(a.id),
                        child: AnimatedContainer(
                          duration: Motion.fast,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: a.id == front.id ? 18 : 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: a.id == front.id
                                ? colors[a.id]
                                : Theme.of(context).colorScheme.onSurface.withValues(alpha: .18),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (rest.isNotEmpty) ...[
              const SizedBox(height: 14),
              _Pile(ledger: widget.ledger, accounts: rest, colors: colors, onTap: _bringToFront),
            ],
            paidLink,
          ],
        );
      },
    );
  }
}

/// Deep, rich card colours from a loan's chart colour.
List<Color> _cardGradient(Color c) => [Color.lerp(c, Colors.black, .38)!, Color.lerp(c, const Color(0xFF06100F), .72)!];

({Due? next, String when, Color tone, int paid, int total}) _status(Ledger l, Account a) {
  final dues = l.duesFor(a.id).where((d) => d.title != 'Paid before DueTrack').toList();
  final next = dues.where((d) => !l.isPaid(d)).firstOrNull;
  final paid = dues.where(l.isPaid).length;
  if (next == null) {
    return (next: null, when: 'ALL PAID', tone: mint, paid: paid, total: dues.length);
  }
  final days = DateUtils.dateOnly(next.dueDate).difference(DateUtils.dateOnly(DateTime.now())).inDays;
  final (label, tone) = switch (days) {
    < 0 => ('${-days} ${-days == 1 ? 'DAY' : 'DAYS'} LATE', const Color(0xFFFF8A80)),
    0 => ('DUE TODAY', const Color(0xFFFFC46B)),
    1 => ('DUE TOMORROW', const Color(0xFFFFC46B)),
    <= 7 => ('DUE IN $days DAYS', const Color(0xFFFFC46B)),
    _ => ('DUE ${dayMonth(next.dueDate).toUpperCase()}', Colors.white70),
  };
  return (next: next, when: label, tone: tone, paid: paid, total: dues.length);
}

class _FrontCard extends ConsumerWidget {
  final Ledger ledger;
  final Account account;
  final Color color;
  final bool open;
  final double width;
  final double height;
  final VoidCallback onToggle;
  const _FrontCard({
    super.key,
    required this.ledger,
    required this.account,
    required this.color,
    required this.open,
    required this.width,
    required this.height,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = _status(ledger, account);
    final next = s.next;
    final left = ledger.outstandingFor(account.id);
    final c = Theme.of(context).colorScheme;

    final card = GestureDetector(
      onTap: onToggle,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(colors: _cardGradient(color), begin: Alignment.topLeft, end: Alignment.bottomRight),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: .22), blurRadius: 24, offset: const Offset(0, 12)),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: CustomPaint(
          painter: _RingsPainter(color),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: DefaultTextStyle(
              style: const TextStyle(color: Colors.white, fontFamily: 'Nunito'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .14),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Text(
                          account.name.trim().characters.first.toUpperCase(),
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              account.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                            ),
                            Text(
                              account.type.label.toUpperCase(),
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: .6),
                                fontSize: 10,
                                letterSpacing: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            next == null ? '₹0' : money(ledger.remainingFor(next)),
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 22, fontFeatures: tabular),
                          ),
                          Text(
                            s.when,
                            style: TextStyle(
                              color: s.tone,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const Spacer(),
                  if (s.total > 1) ...[
                    Row(
                      children: [
                        Text(
                          ledger.paidBeforeFor(account.id) > 0
                              ? '${compactMoney(ledger.paidBeforeFor(account.id))} paid before · ${s.paid} of ${s.total} EMIs'
                              : '${s.paid} of ${s.total} EMIs paid',
                          style: TextStyle(color: Colors.white.withValues(alpha: .75), fontSize: 12),
                        ),
                        const Spacer(),
                        Text(
                          '${(ledger.paidShareFor(account.id) * 100).round()}%',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: .75),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    AnimatedBar(
                      value: ledger.paidShareFor(account.id),
                      height: 5,
                      color: mint,
                      background: Colors.white.withValues(alpha: .15),
                    ),
                    const SizedBox(height: 14),
                  ],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'LEFT TO PAY',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: .55),
                                fontSize: 10,
                                letterSpacing: 1.4,
                              ),
                            ),
                            Text(
                              money(left),
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17, fontFeatures: tabular),
                            ),
                          ],
                        ),
                      ),
                      if (next != null)
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Color.lerp(color, Colors.black, .55),
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () => quickPay(context, ref, ledger, next),
                          child: const Text('Mark paid'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final actions = [
      if (next != null) (Icons.check_circle_outline_rounded, 'Mark\npaid', () => quickPay(context, ref, ledger, next)),
      if (next != null && next.allowPartial)
        (Icons.pie_chart_outline_rounded, 'Part\npay', () => showPaymentSheet(context, dueId: next.id)),
      (Icons.receipt_long_outlined, 'Schedule &\ndetails', () => context.push('/account/${account.id}')),
      (Icons.trending_down_rounded, 'Pay extra,\nfinish sooner', () => context.push('/account/${account.id}')),
    ];

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Actions sit behind the card on the right and show when it swings away.
        Positioned.fill(
          child: AnimatedOpacity(
            duration: Motion.medium,
            opacity: open ? 1 : 0,
            child: IgnorePointer(
              ignoring: !open,
              child: Align(
                alignment: Alignment.centerRight,
                child: SizedBox(
                  width: width * .5,
                  child: GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    childAspectRatio: 1.05,
                    children: [
                      for (final (icon, label, onTap) in actions)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onTap,
                          child: Pressable(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: c.surfaceContainerLow,
                                    border: Border.all(color: c.outlineVariant),
                                  ),
                                  child: Icon(icon, size: 21, color: c.primary),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  label,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 11, height: 1.15, color: c.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        // The card itself: slides left and tilts back to make room.
        AnimatedSlide(
          duration: Motion.medium,
          curve: Motion.curve,
          offset: open ? const Offset(-.56, 0) : Offset.zero,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: open ? 1 : 0),
            duration: Motion.medium,
            curve: Motion.curve,
            builder: (_, t, child) => Transform(
              alignment: Alignment.centerRight,
              transform: Matrix4.identity()
                ..setEntry(3, 2, .0012)
                ..rotateY(-t * math.pi / 9)
                ..scaleByDouble(1 - t * .06, 1 - t * .06, 1, 1),
              child: child,
            ),
            child: card,
          ),
        ),
      ],
    );
  }
}

/// The other loans, stacked like cards in a wallet, each showing its top edge.
class _Pile extends StatelessWidget {
  final Ledger ledger;
  final List<Account> accounts;
  final Map<String, Color> colors;
  final void Function(String id) onTap;
  const _Pile({required this.ledger, required this.accounts, required this.colors, required this.onTap});

  static const _strip = 58.0;
  static const _step = 46.0;

  @override
  Widget build(BuildContext context) {
    final n = accounts.length;
    return SizedBox(
      height: _step * (n - 1) + _strip + 8,
      child: Stack(
        children: [
          for (final (i, a) in accounts.indexed)
            Positioned(
              top: _step * i,
              left: 10.0 * (n - 1 - i) / math.max(1, n - 1),
              right: 10.0 * (n - 1 - i) / math.max(1, n - 1),
              height: _strip + (i == n - 1 ? 8 : 18),
              child: FadeSlideIn(
                index: i,
                child: GestureDetector(
                  onTap: () => onTap(a.id),
                  child: Builder(
                    builder: (context) {
                      final s = _status(ledger, a);
                      return Container(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          gradient: LinearGradient(
                            colors: _cardGradient(colors[a.id]!),
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: .18),
                              blurRadius: 10,
                              offset: const Offset(0, -2),
                            ),
                          ],
                        ),
                        alignment: Alignment.topCenter,
                        child: SizedBox(
                          height: _step,
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  a.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    s.next == null ? 'Paid' : money(ledger.remainingFor(s.next!)),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                      fontFeatures: tabular,
                                    ),
                                  ),
                                  Text(
                                    s.when,
                                    style: TextStyle(
                                      color: s.tone,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Soft rings in the corner of each card, tinted with the loan's colour.
class _RingsPainter extends CustomPainter {
  final Color color;
  _RingsPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final centre = Offset(size.width * .92, size.height * 1.05);
    for (var i = 0; i < 6; i++) {
      canvas.drawCircle(
        centre,
        size.height * (.35 + i * .16),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14
          ..color = Color.lerp(color, Colors.white, .3)!.withValues(alpha: .07 - i * .009),
      );
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.color != color;
}

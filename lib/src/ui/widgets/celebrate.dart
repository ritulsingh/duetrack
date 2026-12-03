import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'sheet_style.dart';

/// A full-screen "paid off" moment with falling confetti.
Future<void> showLoanClosed(BuildContext context, {required String name, required double paid, required int emis}) =>
    showCelebration(
      context,
      title: '$name is paid off!',
      message: emis > 1
          ? 'All $emis EMIs done, ${money(paid)} in total. One less to worry about.'
          : '${money(paid)} cleared. One less to worry about.',
    );

/// The confetti moment, for any win.
Future<void> showCelebration(
  BuildContext context, {
  required String title,
  required String message,
  IconData icon = Icons.emoji_events_rounded,
}) {
  HapticFeedback.heavyImpact();
  return showGeneralDialog(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black.withValues(alpha: .55),
    transitionDuration: const Duration(milliseconds: 350),
    transitionBuilder: (_, a, _, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(
        scale: Tween(begin: .9, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
        child: child,
      ),
    ),
    pageBuilder: (context, _, _) => _Celebration(title: title, message: message, icon: icon),
  );
}

class _Celebration extends StatefulWidget {
  final String title;
  final String message;
  final IconData icon;
  const _Celebration({required this.title, required this.message, required this.icon});

  @override
  State<_Celebration> createState() => _CelebrationState();
}

class _CelebrationState extends State<_Celebration> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))..forward();
  final _bits = List.generate(90, (i) => _Bit(math.Random(i * 7919)));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, _) => CustomPaint(painter: _ConfettiPainter(_bits, _c.value)),
            ),
          ),
        ),
        Center(
          child: Material(
            color: c.surfaceContainerLow,
            borderRadius: BorderRadius.circular(28),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 28, 28, 18),
              child: SizedBox(
                width: 280,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 76,
                      height: 76,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [brand, brandAccent],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: Icon(widget.icon, color: Colors.white, size: 40),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -.3),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.message,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.onSurfaceVariant, height: 1.4),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Nice!')),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Bit {
  final double x, delay, speed, spin, size, sway;
  final Color color;
  _Bit(math.Random r)
    : x = r.nextDouble(),
      delay = r.nextDouble() * .35,
      speed = .7 + r.nextDouble() * .6,
      spin = (r.nextDouble() - .5) * 14,
      size = 6 + r.nextDouble() * 7,
      sway = (r.nextDouble() - .5) * .12,
      color = chartPalette[r.nextInt(8)];
}

class _ConfettiPainter extends CustomPainter {
  final List<_Bit> bits;
  final double t;
  _ConfettiPainter(this.bits, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    for (final b in bits) {
      final p = ((t - b.delay) / (1 - b.delay)).clamp(0.0, 1.0);
      if (p <= 0) continue;
      final y = -20 + p * b.speed * (size.height + 60);
      final x = (b.x + math.sin(p * math.pi * 3) * b.sway) * size.width;
      final fade = p > .85 ? (1 - p) / .15 : 1.0;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p * b.spin);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: b.size, height: b.size * .55),
          const Radius.circular(2),
        ),
        Paint()..color = b.color.withValues(alpha: fade),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

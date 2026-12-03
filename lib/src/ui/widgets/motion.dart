import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// Shared motion: short, soft and consistent everywhere.
class Motion {
  static const fast = Duration(milliseconds: 180);
  static const medium = Duration(milliseconds: 320);
  static const slow = Duration(milliseconds: 650);
  static const curve = Curves.easeOutCubic;
}

/// Fades and slides a list item up into place. [index] staggers items so a
/// list builds top to bottom; items far down appear without delay.
class FadeSlideIn extends StatefulWidget {
  final int index;
  final Widget child;
  const FadeSlideIn({super.key, this.index = 0, required this.child});

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.medium);

  @override
  void initState() {
    super.initState();
    final delay = Duration(milliseconds: 35 * widget.index.clamp(0, 8));
    Future.delayed(delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return widget.child;
    final a = CurvedAnimation(parent: _c, curve: Motion.curve);
    return FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, .08), end: Offset.zero).animate(a),
        child: widget.child,
      ),
    );
  }
}

/// Shrinks slightly while pressed, so taps feel physical. Doesn't take the
/// tap itself: the child's InkWell or button still handles it.
class Pressable extends StatefulWidget {
  final Widget child;
  const Pressable({super.key, required this.child});

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => setState(() => _down = true),
    onPointerUp: (_) => setState(() => _down = false),
    onPointerCancel: (_) => setState(() => _down = false),
    child: AnimatedScale(scale: _down ? .975 : 1, duration: Motion.fast, curve: Motion.curve, child: widget.child),
  );
}

/// A money amount that counts up to its value (and smoothly to new values).
class CountUp extends StatelessWidget {
  final double value;
  final String Function(double) format;
  final TextStyle? style;
  const CountUp({super.key, required this.value, required this.format, this.style});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: value),
    duration: Motion.slow,
    curve: Motion.curve,
    builder: (_, v, _) => Text(format(v), style: (style ?? const TextStyle()).copyWith(fontFeatures: tabular)),
  );
}

/// A rounded progress bar that animates to its value.
class AnimatedBar extends StatelessWidget {
  final double value;
  final Color? color;
  final Color? background;
  final double height;
  const AnimatedBar({super.key, required this.value, this.color, this.background, this.height = 8});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: value.clamp(0.0, 1.0)),
        duration: Motion.slow,
        curve: Motion.curve,
        builder: (_, v, _) => LinearProgressIndicator(
          value: v,
          minHeight: height,
          color: color ?? c.primary,
          backgroundColor: background ?? c.surfaceContainerHighest,
        ),
      ),
    );
  }
}

/// A short celebratory check, shown over the screen after a payment.
Future<void> showPaidBurst(BuildContext context, String label) async {
  HapticFeedback.mediumImpact();
  final overlay = Overlay.of(context);
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _PaidBurst(label: label, onDone: () => entry.remove()),
  );
  overlay.insert(entry);
}

class _PaidBurst extends StatefulWidget {
  final String label;
  final VoidCallback onDone;
  const _PaidBurst({required this.label, required this.onDone});

  @override
  State<_PaidBurst> createState() => _PaidBurstState();
}

class _PaidBurstState extends State<_PaidBurst> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
    ..forward().whenComplete(widget.onDone);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF22A06B);
    final pop = CurvedAnimation(
      parent: _c,
      curve: const Interval(0, .35, curve: Curves.easeOutBack),
    );
    final fade = CurvedAnimation(
      parent: _c,
      curve: const Interval(.75, 1, curve: Curves.easeIn),
    );
    final ring = CurvedAnimation(
      parent: _c,
      curve: const Interval(0, .6, curve: Curves.easeOut),
    );
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Opacity(
          opacity: 1 - fade.value,
          child: Container(
            color: Colors.black.withValues(alpha: .25 * (1 - fade.value) * pop.value.clamp(0, 1)),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 96 + 70 * ring.value,
                      height: 96 + 70 * ring.value,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: green.withValues(alpha: .35 * (1 - ring.value)),
                      ),
                    ),
                    Transform.scale(
                      scale: pop.value,
                      child: Container(
                        width: 96,
                        height: 96,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: green),
                        child: const Icon(Icons.check_rounded, color: Colors.white, size: 60),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Transform.scale(
                  scale: pop.value.clamp(0, 1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .7),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      widget.label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        decoration: TextDecoration.none,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom-right, lifted above the floating tab bar.
class AboveBarFab extends StandardFabLocation with FabEndOffsetX, FabFloatOffsetY {
  const AboveBarFab();

  @override
  double getOffsetY(ScaffoldPrelayoutGeometry scaffoldGeometry, double adjustment) =>
      super.getOffsetY(scaffoldGeometry, adjustment) - 84;
}

/// Two soft, blurred colour blobs that drift slowly behind a screen's top.
class AuroraGlow extends StatefulWidget {
  final double height;
  const AuroraGlow({super.key, this.height = 420});

  @override
  State<AuroraGlow> createState() => _AuroraGlowState();
}

class _AuroraGlowState extends State<AuroraGlow> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 14))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final a = dark ? .45 : .28;
    return IgnorePointer(
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = Curves.easeInOut.transform(_c.value);
            final w = MediaQuery.of(context).size.width;
            return ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 70, sigmaY: 70),
              child: Stack(
                children: [
                  Positioned(
                    left: -60 + 80 * t,
                    top: -80 + 40 * t,
                    child: _blob(260, brand.withValues(alpha: a)),
                  ),
                  Positioned(
                    right: -70 + 60 * (1 - t),
                    top: 10 + 50 * t,
                    child: _blob(230, brandAccent.withValues(alpha: a)),
                  ),
                  Positioned(
                    left: w * .35,
                    top: 140 - 40 * t,
                    child: _blob(160, const Color(0xFF00BCD4).withValues(alpha: a * .5)),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _blob(double size, Color color) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}

/// Placeholder rows with a light sweeping across, shown while data loads.
class SkeletonList extends StatefulWidget {
  final int rows;
  final bool header;
  const SkeletonList({super.key, this.rows = 6, this.header = true});

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final base = cs.surfaceContainerHigh;
    final shine = cs.surfaceContainerHighest;
    Widget box(double w, double h, {double r = 8}) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(r)),
    );
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (r) => LinearGradient(
          colors: [base, shine, base],
          stops: const [.35, .5, .65],
          begin: Alignment(-1.6 + 3.2 * _c.value, -.3),
          end: Alignment(-.6 + 3.2 * _c.value, .3),
        ).createShader(r),
        child: child,
      ),
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        children: [
          if (widget.header) ...[box(double.infinity, 150, r: 24), const SizedBox(height: 22)],
          for (var i = 0; i < widget.rows; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                children: [
                  box(42, 42, r: 13),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [box(140 + (i % 3) * 30, 13), const SizedBox(height: 8), box(90 + (i % 2) * 40, 11)],
                    ),
                  ),
                  box(64, 16),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

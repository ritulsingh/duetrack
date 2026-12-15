import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../daily/device_sync.dart';
import '../../notifications/notification_service.dart';
import '../../sms/sms_store.dart';
import '../../sheets/google_auth.dart';

const brandA = Color(0xFF0F766E);
const brandB = Color(0xFF059669);
const brandInk = Color(0xFF134E4A);

/// Set once the user has signed in or chosen "Skip" on the welcome screen.
const onboardedKey = 'duetrack.onboarded';

/// The brand gradient behind the splash and welcome screens.
class BrandBackground extends StatelessWidget {
  final Widget child;
  const BrandBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(colors: [brandA, brandB], begin: Alignment.topLeft, end: Alignment.bottomRight),
    ),
    child: child,
  );
}

/// The calendar-with-check logo, drawn in code so it scales crisply.
class AppLogo extends StatelessWidget {
  final double size;
  const AppLogo({super.key, this.size = 96});

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _LogoPainter());
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final w = s.width;
    final white = Paint()..color = Colors.white;
    final body = RRect.fromRectAndRadius(Rect.fromLTWH(w * .08, w * .16, w * .84, w * .76), Radius.circular(w * .14));
    c.drawRRect(body, white);
    c.save();
    c.clipRRect(body);
    c.drawRect(
      Rect.fromLTWH(body.left, body.top, body.width, w * .2),
      Paint()..color = brandInk.withValues(alpha: .16),
    );
    c.restore();
    for (final x in [.3, .7]) {
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(w * x - w * .05, w * .06, w * .1, w * .2), Radius.circular(w * .05)),
        white,
      );
    }
    final check = Path()
      ..moveTo(w * .30, w * .60)
      ..lineTo(w * .45, w * .74)
      ..lineTo(w * .72, w * .46);
    c.drawPath(
      check,
      Paint()
        ..color = brandInk
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * .09
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Shown right after the system splash: the logo settles in, the name and
/// tagline fade up, then the app opens Home, or Welcome on first launch.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
    ..forward();

  @override
  void initState() {
    super.initState();
    _decide();
  }

  Future<void> _decide() async {
    final results = await Future.wait([
      SharedPreferences.getInstance(),
      Future<void>.delayed(const Duration(milliseconds: 1300)),
    ]);
    final prefs = results.first as SharedPreferences;
    final signedIn = prefs.getString(GoogleAuth.storageKey) != null;
    final onboarded = signedIn || (prefs.getBool(onboardedKey) ?? false);
    if (!mounted) return;
    if (!onboarded && GoogleAuth.isConfigured) {
      context.go('/welcome');
      return;
    }
    context.go('/');
    // Opened by tapping a reminder: show that payment on top of Home.
    final launch =
        NotificationService.instance.launchRoute ?? await takeLaunchSmsRoute() ?? await takeWidgetLaunchRoute();
    if (launch != null) {
      NotificationService.instance.launchRoute = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => openRoute(launch));
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logo = CurvedAnimation(
      parent: _a,
      curve: const Interval(0, .55, curve: Curves.easeOutBack),
    );
    final text = CurvedAnimation(
      parent: _a,
      curve: const Interval(.35, 1, curve: Curves.easeOut),
    );
    // Starts exactly like the system splash (flat indigo, smaller logo), then
    // the gradient fades in and the logo grows, so there is no visible jump.
    final bg = CurvedAnimation(
      parent: _a,
      curve: const Interval(0, .5, curve: Curves.easeOut),
    );
    return Scaffold(
      backgroundColor: const Color(0xFF0F766E),
      body: AnimatedBuilder(
        animation: bg,
        builder: (_, child) => Stack(
          fit: StackFit.expand,
          children: [
            Opacity(
              opacity: bg.value,
              child: const BrandBackground(child: SizedBox.expand()),
            ),
            child!,
          ],
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: logo,
                builder: (_, child) => Transform.scale(scale: .62 + .38 * logo.value, child: child),
                child: const AppLogo(size: 112),
              ),
              const SizedBox(height: 24),
              FadeTransition(
                opacity: text,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, .4), end: Offset.zero).animate(text),
                  child: const Column(
                    children: [
                      Text(
                        'DueTrack',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.5,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Loans, EMIs and spending in one place',
                        style: TextStyle(color: Color(0xDDFFFFFF), fontSize: 15, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

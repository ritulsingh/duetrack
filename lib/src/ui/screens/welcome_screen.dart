import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../sheets/google_auth.dart';
import 'splash_screen.dart';

/// First launch: what the app does, and one Google sign-in that turns on
/// both Google Sheets access and cloud backup.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  bool _busy = false;

  Future<void> _done() async {
    await (await SharedPreferences.getInstance()).setBool(onboardedKey, true);
    if (mounted) context.go('/');
  }

  Future<void> _signIn() async {
    setState(() => _busy = true);
    await ref.read(googleAuthProvider.notifier).signIn();
    if (!mounted) return;
    setState(() => _busy = false);
    if (ref.read(googleAuthProvider).signedIn) await _done();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(googleAuthProvider);
    return Scaffold(
      body: BrandBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(),
                const Center(child: AppLogo(size: 88)),
                const SizedBox(height: 20),
                const Text(
                  'Welcome to DueTrack',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -.5),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Never miss an EMI, and log spending straight into your Google Sheet.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xDDFFFFFF), fontSize: 15, height: 1.4),
                ),
                const SizedBox(height: 32),
                const _Point(
                  icon: Icons.notifications_active_outlined,
                  title: 'Reminders before every due date',
                  text: 'Loans, EMIs and card bills, with one tap to mark them paid.',
                ),
                const _Point(
                  icon: Icons.table_chart_outlined,
                  title: 'Your Google Sheets, on your phone',
                  text: 'Add and edit rows in any sheet you can access.',
                ),
                const _Point(
                  icon: Icons.cloud_done_outlined,
                  title: 'Backed up to your account',
                  text: 'Switch phones and your loans come back.',
                ),
                const Spacer(flex: 2),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: brandInk,
                    minimumSize: const Size.fromHeight(56),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  onPressed: _busy ? null : _signIn,
                  icon: _busy
                      ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text(
                          'G',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: brandA),
                        ),
                  label: const Text('Continue with Google'),
                ),
                const SizedBox(height: 8),
                const Text(
                  'One sign-in for both Sheets and backup. We only access your spreadsheets.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xBBFFFFFF), fontSize: 12),
                ),
                if (auth.error != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      auth.error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ],
                TextButton(
                  onPressed: _busy ? null : _done,
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  child: const Text('Skip for now'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  const _Point({required this.icon, required this.title, required this.text});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .18),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15),
              ),
              const SizedBox(height: 2),
              Text(text, style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 13)),
            ],
          ),
        ),
      ],
    ),
  );
}

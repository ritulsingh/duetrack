import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../screens/splash_screen.dart';

/// Whether the app asks for fingerprint / Face ID / phone PIN to open.
final appLockProvider = NotifierProvider<AppLockPref, bool>(AppLockPref.new);

class AppLockPref extends Notifier<bool> {
  static const _key = 'duetrack.appLock';

  @override
  bool build() {
    SharedPreferences.getInstance().then((p) => state = p.getBool(_key) ?? false);
    return false;
  }

  /// Turning it on first checks the phone can unlock, and that it's you.
  Future<String?> set(bool on) async {
    if (on) {
      final auth = LocalAuthentication();
      if (!await auth.isDeviceSupported()) {
        return 'Set up a screen lock (PIN, fingerprint or face) on your phone first.';
      }
      final ok = await AppLockGate.unlock(auth);
      if (!ok) return null;
    }
    state = on;
    await (await SharedPreferences.getInstance()).setBool(_key, on);
    return null;
  }
}

/// Covers the app with a lock screen when it starts and when it comes back
/// after more than a minute in the background.
class AppLockGate extends ConsumerStatefulWidget {
  final Widget child;
  const AppLockGate({super.key, required this.child});

  static Future<bool> unlock(LocalAuthentication auth) async {
    try {
      return await auth.authenticate(localizedReason: 'Unlock DueTrack', persistAcrossBackgrounding: true);
    } on PlatformException {
      return false;
    } on LocalAuthException {
      return false;
    }
  }

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate> with WidgetsBindingObserver {
  static const _grace = Duration(minutes: 1);
  final _auth = LocalAuthentication();
  bool _locked = true; // until we know the setting
  bool _checked = false;
  bool _busy = false;
  DateTime? _leftAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SharedPreferences.getInstance().then((p) {
      final on = p.getBool(AppLockPref._key) ?? false;
      if (!mounted) return;
      setState(() {
        _checked = true;
        _locked = on;
      });
      if (on) _tryUnlock();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused || s == AppLifecycleState.hidden) {
      _leftAt ??= DateTime.now();
    } else if (s == AppLifecycleState.resumed) {
      final away = _leftAt == null ? Duration.zero : DateTime.now().difference(_leftAt!);
      _leftAt = null;
      if (!_busy && ref.read(appLockProvider) && away > _grace) {
        setState(() => _locked = true);
        _tryUnlock();
      }
    }
  }

  Future<void> _tryUnlock() async {
    if (_busy) return;
    _busy = true;
    final ok = await AppLockGate.unlock(_auth);
    _busy = false;
    _leftAt = null; // the system prompt itself backgrounds the app briefly
    if (mounted && ok) setState(() => _locked = false);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(appLockProvider, (_, on) {
      if (!on && _locked) setState(() => _locked = false);
    });
    final showLock = !_checked || _locked;
    return Stack(
      children: [
        widget.child,
        if (showLock)
          Positioned.fill(
            child: BrandBackground(
              child: SafeArea(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const AppLogo(size: 88),
                      const SizedBox(height: 20),
                      const Text(
                        'DueTrack is locked',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          decoration: TextDecoration.none,
                        ),
                      ),
                      const SizedBox(height: 28),
                      if (_checked)
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: brandInk,
                            minimumSize: const Size(200, 52),
                          ),
                          onPressed: _tryUnlock,
                          icon: const Icon(Icons.fingerprint),
                          label: const Text('Unlock'),
                        ),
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

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:quick_actions/quick_actions.dart';

import 'firebase_options.dart';
import 'src/cloud/cloud_sync.dart';
import 'src/daily/device_sync.dart';
import 'src/notifications/notification_service.dart';
import 'src/sheets/daily_log.dart';
import 'src/sms/sms_store.dart';
import 'src/ui/router.dart';
import 'src/ui/theme.dart';
import 'src/ui/widgets/app_lock.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('en_IN');
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (e) {
    debugPrint('Cloud backup unavailable: $e'); // app still works on the phone
  }
  await _activateAppCheck();
  final notifications = NotificationService.instance;
  try {
    await notifications.init();
  } catch (e) {
    debugPrint('Notifications unavailable: $e');
  }
  final container = ProviderContainer();
  // Tapping a reminder opens the payment (or sheet) it is about.
  notifications.onOpen = openRoute;
  // "Spent nothing" on the evening reminder: count today, stop nudging.
  notifications.onNoSpend = () => container.read(noSpendDaysProvider.notifier).reload();
  // Tapping "₹450 paid, tap to add it" (Android bank SMS alert).
  listenForSmsTaps(openRoute);
  // The + on the home-screen widget.
  listenForWidgetTaps(openRoute);
  runApp(UncontrolledProviderScope(container: container, child: const DueTrackApp()));
  // Long-press the app icon → "Add expense".
  try {
    const actions = QuickActions();
    await actions.initialize((type) {
      if (type == 'add_expense') router.push('/quick-add');
    });
    await actions.setShortcutItems(const [ShortcutItem(type: 'add_expense', localizedTitle: 'Add expense')]);
  } catch (e) {
    debugPrint('App shortcuts unavailable: $e');
  }
  // A reminder that launched the app is opened by the splash screen.
}

class DueTrackApp extends ConsumerWidget {
  const DueTrackApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keeps scheduled reminders in step with loans, settings and sheets.
    ref.watch(reminderSyncProvider);
    // Keeps loans in step with the cloud while signed in.
    ref.watch(cloudSyncProvider);
    // Feeds the bank SMS alert and the home-screen widget.
    ref.watch(deviceSyncProvider);
    return MaterialApp.router(
      title: 'DueTrack',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: ref.watch(themeModeProvider),
      routerConfig: router,
      builder: (context, child) => AppLockGate(child: child ?? const SizedBox()),
    );
  }
}

/// Gemini (Ask DueTrack) only answers apps that prove who they are. DueTrack
/// isn't installed from a store, so it proves it with the private debug token
/// registered in Firebase, passed in at build time from secrets.json:
/// `flutter build apk --dart-define-from-file=secrets.json`.
Future<void> _activateAppCheck() async {
  const token = String.fromEnvironment('APP_CHECK_DEBUG_TOKEN');
  if (token.isEmpty || Firebase.apps.isEmpty) return;
  try {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: const AndroidDebugProvider(debugToken: token),
      providerApple: const AppleDebugProvider(debugToken: token),
    );
  } catch (e) {
    debugPrint('App Check unavailable: $e');
  }
}

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:quick_actions/quick_actions.dart';

import 'firebase_options.dart';
import 'src/cloud/cloud_sync.dart';
import 'src/notifications/notification_service.dart';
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
  final notifications = NotificationService.instance;
  try {
    await notifications.init();
  } catch (e) {
    debugPrint('Notifications unavailable: $e');
  }
  // Tapping a reminder opens the payment (or sheet) it is about.
  notifications.onOpen = (route) => router.push(route);
  runApp(const ProviderScope(child: DueTrackApp()));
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

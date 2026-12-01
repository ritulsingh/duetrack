import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'firebase_options.dart';
import 'src/cloud/cloud_sync.dart';
import 'src/notifications/notification_service.dart';
import 'src/ui/router.dart';
import 'src/ui/theme.dart';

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
  final launch = notifications.launchRoute;
  if (launch != null) {
    WidgetsBinding.instance.addPostFrameCallback((_) => router.push(launch));
  }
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
    );
  }
}

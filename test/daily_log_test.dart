import 'package:duetrack/src/notifications/notification_service.dart';
import 'package:duetrack/src/sheets/daily_log.dart';
import 'package:duetrack/src/sheets/sheet_table.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 14, 21);
  final t = SheetTable.analyze([
    ['Date', 'Description', 'Category', 'Amount'],
    ['10 December 2026', 'Chai', 'Food', '15'],
    ['11 December 2026', 'Chai', 'Food', '20'],
    ['12 December 2026', 'Petrol', 'Travel', '500'],
    ['13 December 2026', 'Chai', 'Food', '20'],
    ['13 December 2026', 'Petrol', 'Travel', '600'],
    ['13 December 2026', 'Amazon', 'Shopping', '1523'],
    ['1 August 2026', 'Gym fee', 'Health', '2000'],
    ['2 August 2026', 'Gym fee', 'Health', '2000'],
  ], const []);

  group('streak', () {
    test('counts back from yesterday while today is not logged yet', () {
      expect(logStreak(loggedDays(t), {}, now), 4); // 10–13 Dec
    });

    test('today counts once logged', () {
      expect(logStreak({...loggedDays(t), '2026-12-14'}, {}, now), 5);
    });

    test('a "spent nothing" day keeps it going, a missed day ends it', () {
      final days = {'2026-12-13', '2026-12-11', '2026-12-10'};
      expect(logStreak(days, {}, now), 1);
      expect(logStreak(days, {'2026-12-12'}, now), 4);
    });

    test('nothing logged is zero', () {
      expect(logStreak({}, {}, now), 0);
    });
  });

  test('usual items: bought at least twice lately, most often first, latest price', () {
    final u = usualItems(t, now);
    expect(u.map((e) => e.desc), ['Chai', 'Petrol']);
    expect(u.first.amount, 20);
    expect(u.first.category, 'Food');
    expect(u[1].amount, 600);
  });

  test("today's entries", () {
    expect(todaysEntries(t, DateTime(2026, 12, 13)).length, 3);
    expect(todaysEntries(t, now), isEmpty);
  });

  group('reply to the reminder', () {
    NotificationResponse reply(String? text) => NotificationResponse(
      notificationResponseType: NotificationResponseType.selectedNotificationAction,
      actionId: NotificationService.logAction,
      input: text,
      payload: '/today',
    );

    test('"120 chai" opens Add expense filled in, to save straight away', () {
      final uri = Uri.parse(NotificationService.routeFor(reply('120 chai'))!);
      expect(uri.path, '/quick-add');
      expect(uri.queryParameters['amount'], '120.0');
      expect(uri.queryParameters['desc'], 'Chai');
      expect(uri.queryParameters['auto'], '1');
    });

    test('no amount: filled in but not saved', () {
      final uri = Uri.parse(NotificationService.routeFor(reply('lunch'))!);
      expect(uri.queryParameters['desc'], 'Lunch');
      expect(uri.queryParameters.containsKey('auto'), isFalse);
    });

    test('empty reply or plain tap opens Today', () {
      expect(NotificationService.routeFor(reply('  ')), '/today');
      expect(
        NotificationService.routeFor(
          const NotificationResponse(
            notificationResponseType: NotificationResponseType.selectedNotification,
            payload: '/today',
          ),
        ),
        '/today',
      );
    });
  });
}

import 'dart:io';

import 'package:duetrack/src/sheets/sheet_cache.dart';
import 'package:duetrack/src/sheets/sheets_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A sheet that can be switched offline.
class _FakeSource implements SheetSource {
  bool online = true;
  final rows = <List<String>>[
    ['Date', 'Description', 'Amount'],
    ['1 December 2026', 'Tea', '20'],
  ];
  final written = <int, Map<int, String>>{};

  void _check() {
    if (!online) throw const SocketException('no internet');
  }

  @override
  bool get canWrite => true;
  @override
  Future<SpreadsheetInfo> info(String id) async {
    _check();
    return SpreadsheetInfo(id, 'Test', const [TabInfo('Log', 0)]);
  }

  @override
  Future<List<List<String>>> values(String id, TabInfo tab) async {
    _check();
    return rows;
  }

  @override
  Future<List<List<String>>> formulas(String id, TabInfo tab) async {
    _check();
    return rows;
  }

  @override
  Future<void> writeCells(String id, TabInfo tab, int row, Map<int, String> cells) async {
    _check();
    written[row] = cells;
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('shows saved data offline and syncs queued entries later', () async {
    final fake = _FakeSource();
    var offline = false, pending = 0, synced = 0;
    final src = CachingSheetSource(fake,
        onOffline: (v) => offline = v, onPending: (n) => pending = n, onSynced: () => synced++);
    const tab = TabInfo('Log', 0);

    // Online once, so the data is saved.
    expect((await src.values('s', tab)).length, 2);
    expect((await src.info('s')).title, 'Test');

    // Offline: saved data comes back, and a new entry is queued.
    fake.online = false;
    expect((await src.values('s', tab)).length, 2);
    expect(offline, isTrue);
    await src.writeCells('s', tab, 3, {0: '2 December 2026', 1: 'Lunch', 2: '150'});
    expect(pending, 1);
    final shown = await src.values('s', tab);
    expect(shown.length, 3, reason: 'the queued entry shows as if saved');
    expect(shown[2][1], 'Lunch');

    // Back online: the queue is written to the sheet.
    fake.online = true;
    await src.flush();
    expect(fake.written[3]?[1], 'Lunch');
    expect(pending, 0);
    expect(synced, 1);
  });

  test('never-opened sheet offline gives a clear message', () async {
    final fake = _FakeSource()..online = false;
    final src = CachingSheetSource(fake, onOffline: (_) {}, onPending: (_) {}, onSynced: () {});
    expect(() => src.info('x'), throwsA(isA<SheetsException>()));
  });
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'sheets_api.dart';

/// Whether sheets are being shown from saved data, and how many entries are
/// waiting to be written once the phone is back online.
typedef SheetSync = ({bool offline, int pending, DateTime? updatedAt});

final sheetSyncProvider = NotifierProvider<SheetSyncNotifier, SheetSync>(SheetSyncNotifier.new);

class SheetSyncNotifier extends Notifier<SheetSync> {
  @override
  SheetSync build() {
    CachingSheetSource.pendingCount().then((n) => setPending(n));
    return (offline: false, pending: 0, updatedAt: null);
  }

  void setOffline(bool v) {
    if (state.offline != v) state = (offline: v, pending: state.pending, updatedAt: state.updatedAt);
  }

  void setPending(int n) {
    if (state.pending != n) state = (offline: state.offline, pending: n, updatedAt: state.updatedAt);
  }

  /// Fresh data just came from Google.
  void setFresh() => state = (offline: false, pending: state.pending, updatedAt: DateTime.now());
}

/// No connection (as opposed to Google saying no).
bool isNetworkError(Object e) =>
    e is SocketException || e is http.ClientException || e is TimeoutException || e is HandshakeException;

/// Wraps a [SheetSource] so the last data seen is saved on the phone and
/// shown when there's no internet, and new entries made offline are queued
/// and written to Google Sheets when the connection comes back.
class CachingSheetSource implements SheetSource {
  final SheetSource inner;
  final void Function(bool offline) onOffline;
  final void Function(int pending) onPending;
  final void Function() onSynced;
  final void Function() onFresh;

  CachingSheetSource(
    this.inner, {
    required this.onOffline,
    required this.onPending,
    required this.onSynced,
    this.onFresh = _none,
  });

  static void _none() {}

  static const _queueKey = 'duetrack.sheetQueue';
  static const _timeout = Duration(seconds: 15);
  static bool _flushing = false;

  @override
  bool get canWrite => inner.canWrite;

  static Future<int> pendingCount() async => (await _queue()).length;

  static Future<List<Map<String, dynamic>>> _queue() async {
    final raw = (await SharedPreferences.getInstance()).getString(_queueKey);
    return raw == null ? [] : [for (final e in jsonDecode(raw) as List) Map<String, dynamic>.from(e as Map)];
  }

  static Future<void> _saveQueue(List<Map<String, dynamic>> q) async =>
      (await SharedPreferences.getInstance()).setString(_queueKey, jsonEncode(q));

  // ---------------------------------------------------------------- reads

  Future<T> _read<T>(String key, Future<T> Function() fetch, Object? Function(T) toJson, T Function(Object?) fromJson) async {
    final p = await SharedPreferences.getInstance();
    try {
      final v = await fetch().timeout(_timeout);
      await p.setString(key, jsonEncode(toJson(v)));
      onOffline(false);
      onFresh();
      unawaited(flush());
      return v;
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
      final saved = p.getString(key);
      if (saved == null) throw const SheetsException("You're offline, and this sheet hasn't been opened on this phone before.");
      onOffline(true);
      return fromJson(jsonDecode(saved));
    }
  }

  static List<List<String>> _grid(Object? j) => [
        for (final r in j as List) [for (final c in r as List) c as String],
      ];

  @override
  Future<SpreadsheetInfo> info(String id) => _read(
        'duetrack.sc.info.$id',
        () => inner.info(id),
        (i) => {
          'title': i.title,
          'tabs': [
            for (final t in i.tabs) [t.title, t.gid],
          ],
        },
        (j) {
          final m = j as Map;
          return SpreadsheetInfo(id, m['title'] as String, [
            for (final t in m['tabs'] as List) TabInfo((t as List)[0] as String, t[1] as int),
          ]);
        },
      );

  @override
  Future<List<List<String>>> values(String id, TabInfo tab) async =>
      _withPending(id, tab, await _read('duetrack.sc.v.$id.${tab.gid}', () => inner.values(id, tab), (v) => v, _grid), formulas: false);

  @override
  Future<List<List<String>>> formulas(String id, TabInfo tab) async =>
      _withPending(id, tab, await _read('duetrack.sc.f.$id.${tab.gid}', () => inner.formulas(id, tab), (v) => v, _grid), formulas: true);

  /// Shows queued entries as if they were already in the sheet.
  Future<List<List<String>>> _withPending(String id, TabInfo tab, List<List<String>> grid, {required bool formulas}) async {
    final q = (await _queue()).where((e) => e['id'] == id && e['gid'] == tab.gid).toList();
    if (q.isEmpty) return grid;
    final out = [for (final r in grid) [...r]];
    for (final e in q) {
      final row = (e['row'] as int) - 1;
      while (out.length <= row) {
        out.add(<String>[]);
      }
      final cells = (e['cells'] as Map).map((k, v) => MapEntry(int.parse(k as String), v as String));
      for (final c in cells.entries) {
        // Formula results can't be worked out offline; leave those blank.
        final v = !formulas && c.value.startsWith('=') ? '' : c.value;
        while (out[row].length <= c.key) {
          out[row].add('');
        }
        out[row][c.key] = v;
      }
    }
    return out;
  }

  // --------------------------------------------------------------- writes

  @override
  Future<void> writeCells(String id, TabInfo tab, int row, Map<int, String> cells) async {
    try {
      await inner.writeCells(id, tab, row, cells).timeout(_timeout);
      onOffline(false);
      unawaited(flush());
    } catch (e) {
      if (!isNetworkError(e) || !inner.canWrite) rethrow;
      final q = await _queue();
      q.add({
        'id': id,
        'tab': tab.title,
        'gid': tab.gid,
        'row': row,
        'cells': {for (final c in cells.entries) '${c.key}': c.value},
      });
      await _saveQueue(q);
      onOffline(true);
      onPending(q.length);
    }
  }

  /// Writes queued entries, oldest first. Stops at the first network error;
  /// an entry Google refuses (sheet deleted, no access) is dropped.
  Future<void> flush() async {
    if (_flushing || !inner.canWrite) return;
    _flushing = true;
    var wrote = false;
    try {
      final q = await _queue();
      while (q.isNotEmpty) {
        final e = q.first;
        final cells = (e['cells'] as Map).map((k, v) => MapEntry(int.parse(k as String), v as String));
        try {
          await inner.writeCells(e['id'] as String, TabInfo(e['tab'] as String, e['gid'] as int), e['row'] as int, cells).timeout(_timeout);
          wrote = true;
        } catch (err) {
          if (isNetworkError(err)) break;
        }
        q.removeAt(0);
        await _saveQueue(q);
      }
      onPending(q.length);
      if (wrote) onSynced();
    } finally {
      _flushing = false;
    }
  }
}

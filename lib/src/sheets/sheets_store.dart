import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'google_auth.dart';
import 'sheet_table.dart';
import 'sheet_cache.dart';
import 'sheets_api.dart';

class ConnectedSheet {
  final String id;
  final String title;

  /// Tabs (by gid) the user chose to see. Null means all tabs.
  final List<int>? tabs;
  const ConnectedSheet(this.id, this.title, {this.tabs});

  /// The chosen tabs, in the spreadsheet's own order.
  List<TabInfo> visibleTabs(List<TabInfo> all) {
    final chosen = tabs;
    if (chosen == null) return all;
    final visible = all.where((t) => chosen.contains(t.gid)).toList();
    return visible.isEmpty ? all : visible; // chosen tabs were deleted from the sheet
  }

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'tabs': tabs};
  factory ConnectedSheet.fromJson(Map<String, dynamic> j) => ConnectedSheet(
    j['id'] as String,
    j['title'] as String,
    tabs: (j['tabs'] as List?)?.map((e) => e as int).toList(),
  );
}

/// Signed in → Sheets API (read + write). Otherwise → public read-only.
/// Either way, wrapped so sheets still open offline from saved data and
/// entries made offline are written when the connection is back.
Timer? _changed;

final sheetSourceProvider = Provider<SheetSource>((ref) {
  final auth = ref.watch(googleAuthProvider);
  final notifier = ref.read(googleAuthProvider.notifier);
  final SheetSource inner = auth.signedIn
      ? ApiSheetSource(token: notifier.accessToken, onUnauthorized: notifier.clearToken)
      : PublicSheetSource();
  final sync = ref.read(sheetSyncProvider.notifier);
  final src = CachingSheetSource(
    inner,
    onOffline: sync.setOffline,
    onPending: sync.setPending,
    onFresh: sync.setFresh,
    // Rebuilding the source reloads every open tab with the synced entries.
    onSynced: ref.invalidateSelf,
    // Newer data arrived after the saved copy was shown. Several tabs can
    // land together, so wait a moment and reload once.
    onChanged: () {
      _changed?.cancel();
      _changed = Timer(const Duration(milliseconds: 250), ref.invalidateSelf);
    },
  );
  Future.microtask(src.flush);
  // Try again whenever the app comes back to the front.
  final life = AppLifecycleListener(onResume: src.flush);
  ref.onDispose(life.dispose);
  return src;
});

final connectedSheetsProvider = AsyncNotifierProvider<ConnectedSheets, List<ConnectedSheet>>(ConnectedSheets.new);

/// Sheets the user has pasted into the app, saved on the device.
class ConnectedSheets extends AsyncNotifier<List<ConnectedSheet>> {
  static const _key = 'duetrack.sheets.v1';

  @override
  Future<List<ConnectedSheet>> build() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return const [];
    return [for (final e in jsonDecode(raw) as List) ConnectedSheet.fromJson(Map<String, dynamic>.from(e as Map))];
  }

  Future<void> _save(List<ConnectedSheet> list) async {
    state = AsyncData(list);
    await (await SharedPreferences.getInstance()).setString(_key, jsonEncode(list.map((e) => e.toJson()).toList()));
  }

  ConnectedSheet? byId(String id) => state.value?.where((s) => s.id == id).firstOrNull;

  /// Opens the link to check access and list its tabs. Nothing is saved yet.
  Future<SpreadsheetInfo> inspect(String link) async {
    final id = spreadsheetIdFrom(link);
    if (id == null) throw const SheetsException('That does not look like a Google Sheets link.');
    return ref.read(sheetSourceProvider).info(id);
  }

  /// Saves the sheet with the tabs to show (null = all), newest on top.
  Future<ConnectedSheet> save(SpreadsheetInfo info, List<int>? tabs) async {
    final sheet = ConnectedSheet(info.id, info.title, tabs: tabs);
    final list = [...?state.value]..removeWhere((s) => s.id == info.id);
    await _save([sheet, ...list]);
    return sheet;
  }

  /// Changes which tabs are shown, keeping the sheet's place in the list.
  Future<void> setTabs(String id, List<int>? tabs) => _save([
    for (final s in [...?state.value]) s.id == id ? ConnectedSheet(s.id, s.title, tabs: tabs) : s,
  ]);

  Future<void> remove(String id) => _save([...?state.value]..removeWhere((s) => s.id == id));
}

final spreadsheetInfoProvider = FutureProvider.family<SpreadsheetInfo, String>(
  (ref, id) => ref.watch(sheetSourceProvider).info(id),
);

typedef TabKey = ({String id, String tab, int gid});

final sheetTableProvider = FutureProvider.family<SheetTable, TabKey>((ref, key) async {
  final src = ref.watch(sheetSourceProvider);
  final tab = TabInfo(key.tab, key.gid);
  final results = await Future.wait([src.values(key.id, tab), src.formulas(key.id, tab)]);
  return SheetTable.analyze(results[0], results[1]);
});

/// The tab as it is in Google Sheets right now, for working out where a new
/// entry goes.
Future<SheetTable> freshTable(WidgetRef ref, TabKey key) async {
  final src = ref.read(sheetSourceProvider);
  if (src is CachingSheetSource) await src.ensureFresh(key.id, TabInfo(key.tab, key.gid));
  ref.invalidate(sheetTableProvider(key));
  return ref.read(sheetTableProvider(key).future);
}

/// Pull to refresh: drops what's loaded and reads the sheets again.
Future<void> refreshSheets(WidgetRef ref, {TabKey? tab}) async {
  ref.invalidate(sheetSourceProvider);
  try {
    if (tab != null) await ref.read(sheetTableProvider(tab).future);
    await ref.read(connectedSheetsProvider.future);
  } catch (_) {
    // Errors show on the screen itself.
  }
}

/// "Updated just now", "Updated 5 min ago", "Updated at 10:30".
String updatedLabel(DateTime? t) {
  if (t == null) return '';
  final m = DateTime.now().difference(t).inMinutes;
  if (m < 1) return 'Updated just now';
  if (m < 60) return 'Updated $m min ago';
  final h = t.hour, mm = t.minute.toString().padLeft(2, '0');
  return 'Updated at $h:$mm';
}

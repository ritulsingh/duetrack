import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// Where the ledger is saved. Swap the implementation to move storage to
/// Firestore, or add a second one that mirrors changes to Google Sheets.
abstract class LedgerRepository {
  Future<Ledger> load();
  Future<void> save(Ledger ledger);
}

/// Saves everything on the device as one JSON document.
class LocalLedgerRepository implements LedgerRepository {
  static const _key = 'duetrack.ledger.v1';

  @override
  Future<Ledger> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return _starter();
    return Ledger.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  @override
  Future<void> save(Ledger ledger) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(ledger.toJson()));
  }

  Ledger _starter() => const Ledger(
    categories: [
      Category(id: 'cat-personal', name: 'Personal finance'),
      Category(id: 'cat-family', name: 'Friends & family'),
    ],
  );
}

/// When this phone's copy of the ledger last changed (ms since epoch).
/// Cloud sync compares it with the cloud copy to decide which is newer.
class LedgerStamp {
  static const _key = 'duetrack.ledger.updatedAt';

  static Future<int> get() async => (await SharedPreferences.getInstance()).getInt(_key) ?? 0;

  static Future<int> set([int? ms]) async {
    final v = ms ?? DateTime.now().millisecondsSinceEpoch;
    await (await SharedPreferences.getInstance()).setInt(_key, v);
    return v;
  }
}

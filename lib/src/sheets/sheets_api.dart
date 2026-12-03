import 'dart:convert';

import 'package:http/http.dart' as http;

/// Pulls the spreadsheet ID out of a pasted link (or accepts a bare ID).
String? spreadsheetIdFrom(String input) {
  final s = input.trim();
  final m = RegExp(r'/spreadsheets/d/([a-zA-Z0-9_-]{20,})').firstMatch(s);
  if (m != null) return m.group(1);
  if (RegExp(r'^[a-zA-Z0-9_-]{25,}$').hasMatch(s)) return s;
  return null;
}

class TabInfo {
  final String title;
  final int gid;
  const TabInfo(this.title, this.gid);
}

class SpreadsheetInfo {
  final String id;
  final String title;
  final List<TabInfo> tabs;
  const SpreadsheetInfo(this.id, this.title, this.tabs);
}

class SheetsException implements Exception {
  final String message;
  const SheetsException(this.message);
  @override
  String toString() => message;
}

/// Where a spreadsheet's data comes from.
abstract class SheetSource {
  bool get canWrite;
  Future<SpreadsheetInfo> info(String id);

  /// Cell values as shown in Google Sheets, row by row.
  Future<List<List<String>>> values(String id, TabInfo tab);

  /// Raw formulas ("=SUM(...)") or values, row by row. Empty when unknown.
  Future<List<List<String>>> formulas(String id, TabInfo tab);

  /// Writes [cells] (0-based column → text) into the 1-based sheet [row].
  Future<void> writeCells(String id, TabInfo tab, int row, Map<int, String> cells);
}

/// Signed-in access through the Google Sheets API: read and write.
class ApiSheetSource implements SheetSource {
  final Future<String?> Function() token;
  final Future<void> Function(String) onUnauthorized;
  ApiSheetSource({required this.token, required this.onUnauthorized});

  static const _base = 'https://sheets.googleapis.com/v4/spreadsheets';

  @override
  bool get canWrite => true;

  Future<Map<String, dynamic>> _send(String method, Uri uri, {Object? body}) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      final t = await token();
      if (t == null) throw const SheetsException('Sign in with Google to continue.');
      final headers = {'Authorization': 'Bearer $t', 'Content-Type': 'application/json'};
      final res = method == 'GET'
          ? await http.get(uri, headers: headers)
          : await http.post(uri, headers: headers, body: jsonEncode(body));
      if (res.statusCode == 401 && attempt == 0) {
        await onUnauthorized(t);
        continue;
      }
      if (res.statusCode >= 200 && res.statusCode < 300) {
        return res.body.isEmpty ? {} : jsonDecode(res.body) as Map<String, dynamic>;
      }
      throw SheetsException(switch (res.statusCode) {
        403 => 'Your Google account does not have access to this sheet. Ask the owner to share it with you.',
        404 => 'Sheet not found. Check the link.',
        429 => 'Google is limiting requests. Wait a minute and try again.',
        400 => 'Google Sheets could not save that. Check the sheet is still set up the same way.',
        _ => 'Google Sheets is having trouble right now. Try again in a minute.',
      });
    }
    throw const SheetsException('Sign in again to continue.');
  }

  /// Makes a new spreadsheet in the user's Drive with one tab and a bold,
  /// frozen header row. Returns its id.
  Future<String> create({required String title, required String tab, required List<String> header}) async {
    final j = await _send(
      'POST',
      Uri.parse(_base),
      body: {
        'properties': {'title': title},
        'sheets': [
          {
            'properties': {
              'title': tab,
              'gridProperties': {'frozenRowCount': 1},
            },
            'data': [
              {
                'startRow': 0,
                'startColumn': 0,
                'rowData': [
                  {
                    'values': [
                      for (final h in header)
                        {
                          'userEnteredValue': {'stringValue': h},
                          'userEnteredFormat': {
                            'textFormat': {'bold': true},
                          },
                        },
                    ],
                  },
                ],
              },
            ],
          },
        ],
      },
    );
    return j['spreadsheetId'] as String;
  }

  @override
  Future<SpreadsheetInfo> info(String id) async {
    final j = await _send(
      'GET',
      Uri.parse('$_base/$id?fields=properties.title,sheets.properties(sheetId,title,hidden)'),
    );
    final tabs = [
      for (final s in (j['sheets'] as List? ?? const []))
        if ((s['properties']['hidden'] as bool?) != true)
          TabInfo(s['properties']['title'] as String, s['properties']['sheetId'] as int),
    ];
    return SpreadsheetInfo(id, (j['properties']?['title'] as String?) ?? 'Untitled sheet', tabs);
  }

  Future<List<List<String>>> _values(String id, TabInfo tab, String render) async {
    final range = Uri.encodeComponent(_quote(tab.title));
    final j = await _send('GET', Uri.parse('$_base/$id/values/$range?valueRenderOption=$render'));
    return [
      for (final r in (j['values'] as List? ?? const [])) [for (final c in r as List) c?.toString() ?? ''],
    ];
  }

  @override
  Future<List<List<String>>> values(String id, TabInfo tab) => _values(id, tab, 'FORMATTED_VALUE');

  @override
  Future<List<List<String>>> formulas(String id, TabInfo tab) => _values(id, tab, 'FORMULA');

  @override
  Future<void> writeCells(String id, TabInfo tab, int row, Map<int, String> cells) async {
    if (cells.isEmpty) return;
    await _send(
      'POST',
      Uri.parse('$_base/$id/values:batchUpdate'),
      body: {
        'valueInputOption': 'USER_ENTERED',
        'data': [
          for (final e in cells.entries)
            {
              'range': '${_quote(tab.title)}!${columnLetter(e.key)}$row',
              'values': [
                [e.value],
              ],
            },
        ],
      },
    );
  }

  static String _quote(String title) => "'${title.replaceAll("'", "''")}'";
}

/// No sign-in: reads sheets shared as "Anyone with the link". Read-only.
class PublicSheetSource implements SheetSource {
  @override
  bool get canWrite => false;

  @override
  Future<SpreadsheetInfo> info(String id) async {
    final res = await http.get(Uri.parse('https://docs.google.com/spreadsheets/d/$id/htmlview'));
    if (res.statusCode != 200 || res.body.contains('accounts.google.com/ServiceLogin')) {
      throw const SheetsException('This sheet is private. Sign in with Google to open it.');
    }
    final body = utf8.decode(res.bodyBytes);
    final tabs = [
      for (final m in RegExp(
        r'items\.push\(\{name: "((?:[^"\\]|\\.)*)", pageUrl: "[^"]*", gid: "(\d+)"',
      ).allMatches(body))
        TabInfo(_unescape(m.group(1)!), int.parse(m.group(2)!)),
    ];
    if (tabs.isEmpty) throw const SheetsException('Could not read this sheet. Is it shared as "Anyone with the link"?');
    final title =
        RegExp(r'<title>(.*?) - Google (?:Drive|Sheets)</title>').firstMatch(body)?.group(1) ?? 'Shared sheet';
    return SpreadsheetInfo(id, _unescape(title), tabs);
  }

  @override
  Future<List<List<String>>> values(String id, TabInfo tab) async {
    final res = await http.get(
      Uri.parse('https://docs.google.com/spreadsheets/d/$id/export?format=csv&gid=${tab.gid}'),
    );
    if (res.statusCode != 200) throw const SheetsException('Could not load this tab.');
    return parseCsv(utf8.decode(res.bodyBytes));
  }

  @override
  Future<List<List<String>>> formulas(String id, TabInfo tab) async => const [];

  @override
  Future<void> writeCells(String id, TabInfo tab, int row, Map<int, String> cells) =>
      throw const SheetsException('Sign in with Google to edit this sheet.');

  static String _unescape(String s) => s
      .replaceAll(r'\/', '/')
      .replaceAll(r'\"', '"')
      .replaceAll('&amp;', '&')
      .replaceAll('&#39;', "'")
      .replaceAllMapped(RegExp(r'\\u([0-9a-fA-F]{4})'), (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)));
}

/// 0 → A, 25 → Z, 26 → AA.
String columnLetter(int index) {
  var n = index + 1;
  var s = '';
  while (n > 0) {
    final r = (n - 1) % 26;
    s = String.fromCharCode(65 + r) + s;
    n = (n - 1) ~/ 26;
  }
  return s;
}

/// Minimal RFC 4180 CSV parser (quoted fields, embedded commas and newlines).
List<List<String>> parseCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var inQuotes = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (inQuotes) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(c);
      }
    } else if (c == '"') {
      inQuotes = true;
    } else if (c == ',') {
      row.add(field.toString());
      field.clear();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(field.toString());
      field.clear();
      rows.add(row);
      row = <String>[];
    } else {
      field.write(c);
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) {
    row.add(field.toString());
    rows.add(row);
  }
  return rows;
}

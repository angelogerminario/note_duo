import 'package:timezone/data/latest_10y.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

// iCalendar's content lines, text and times (RFC 5545), read by `ics.dart` and written by
// `ics_write.dart`; not exported from the package.

// Content lines (RFC 5545 §3.1).

/// A content line: its name (upper case, a group's prefix gone), parameters and value.
typedef IcsLine = ({String name, Map<String, String> params, String value});

/// The lines with their folds joined (a line starting with a space or a tab goes on the last).
List<String> icsUnfold(String text) {
  final out = <String>[];
  for (final raw in text.split(RegExp(r'\r\n|\n|\r'))) {
    if (raw.isEmpty) continue;
    if ((raw.startsWith(' ') || raw.startsWith('\t')) && out.isNotEmpty) {
      out.last += raw.substring(1);
    } else {
      out.add(raw);
    }
  }
  return out;
}

/// `NAME;PARAM=a;OTHER="b:c":value`: the first colon outside quotes ends the name and its
/// parameters.
IcsLine? icsParse(String s) {
  var quoted = false, colon = -1;
  final cuts = <int>[];
  for (var i = 0; i < s.length && colon < 0; i++) {
    switch (s.codeUnitAt(i)) {
      case 0x22:
        quoted = !quoted;
      case 0x3B when !quoted:
        cuts.add(i);
      case 0x3A when !quoted:
        colon = i;
    }
  }
  if (colon <= 0) return null;
  final head = s.substring(0, colon), parts = <String>[];
  var from = 0;
  for (final c in cuts) {
    parts.add(head.substring(from, c));
    from = c + 1;
  }
  parts.add(head.substring(from));
  final params = <String, String>{};
  for (final p in parts.skip(1)) {
    final eq = p.indexOf('=');
    if (eq > 0) params[p.substring(0, eq).toUpperCase()] = p.substring(eq + 1).replaceAll('"', '');
  }
  // A group's prefix (`item1.URL`) is not part of the name.
  final name = parts.first.toUpperCase();
  return (name: name.substring(name.lastIndexOf('.') + 1), params: params, value: s.substring(colon + 1));
}

/// A TEXT value unescaped (`\n`, `\,`, `\;`, `\\`).
String icsText(String v) => v.replaceAllMapped(RegExp(r'\\([nN,;\\])'), (m) {
  final c = m[1]!;
  return c == 'n' || c == 'N' ? '\n' : c;
});

// Times.

var _zonesReady = false;
void ensureIcsZones() {
  if (_zonesReady) return;
  zones.initializeTimeZones();
  _zonesReady = true;
}

/// Windows' names for the zones Outlook writes most, as IANA's.
const _windowsZones = {
  'W. Europe Standard Time': 'Europe/Berlin',
  'Romance Standard Time': 'Europe/Paris',
  'Central Europe Standard Time': 'Europe/Budapest',
  'Central European Standard Time': 'Europe/Warsaw',
  'GMT Standard Time': 'Europe/London',
  'E. Europe Standard Time': 'Europe/Chisinau',
  'FLE Standard Time': 'Europe/Kiev',
  'GTB Standard Time': 'Europe/Bucharest',
  'Russian Standard Time': 'Europe/Moscow',
  'Eastern Standard Time': 'America/New_York',
  'Central Standard Time': 'America/Chicago',
  'Mountain Standard Time': 'America/Denver',
  'Pacific Standard Time': 'America/Los_Angeles',
  'Tokyo Standard Time': 'Asia/Tokyo',
  'China Standard Time': 'Asia/Shanghai',
  'India Standard Time': 'Asia/Kolkata',
  'AUS Eastern Standard Time': 'Australia/Sydney',
  'UTC': 'UTC',
};

/// The zone named [name] (IANA's, Windows', Mozilla's `/mozilla.org/…/Europe/Rome`), or null.
tz.Location? icsZone(String name) {
  final n = name.trim();
  final parts = n.split('/').where((p) => p.isNotEmpty).toList();
  for (final candidate in [
    n,
    ?_windowsZones[n],
    if (parts.length >= 2) '${parts[parts.length - 2]}/${parts.last}',
    if (parts.length >= 3) parts.sublist(parts.length - 3).join('/'),
  ]) {
    try {
      return tz.getLocation(candidate);
    } on Object {
      continue;
    }
  }
  return null;
}

final _icsStamp = RegExp(r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})?(Z)?)?$');

/// A DATE or DATE-TIME [value] on this device's clock (a date: its midnight, `date` true).
({DateTime at, bool date})? icsTime(String value, String? zone, tz.Location? fallback) {
  final m = _icsStamp.firstMatch(value.trim());
  if (m == null) return null;
  int n(int i) => int.parse(m[i] ?? '0');
  if (m[4] == null) return (at: DateTime(n(1), n(2), n(3)), date: true);
  final (y, mo, d, h, mi, s) = (n(1), n(2), n(3), n(4), n(5), n(6));
  if (m[7] != null) return (at: DateTime.utc(y, mo, d, h, mi, s).toLocal(), date: false);
  final where = zone == null ? null : (icsZone(zone) ?? fallback);
  if (where == null) return (at: DateTime(y, mo, d, h, mi, s), date: false);
  final instant = tz.TZDateTime(where, y, mo, d, h, mi, s).millisecondsSinceEpoch;
  return (at: DateTime.fromMillisecondsSinceEpoch(instant), date: false);
}

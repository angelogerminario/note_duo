import 'dart:convert';

import 'package:timezone/timezone.dart' as tz;

import 'days.dart';
import 'ics_lines.dart';

// One VEVENT's lines, changed line by line (`ics_write.dart`), and the times written in it.

/// How an event's times are written: as dates (all day), in UTC, in a zone (`TZID`), or
/// floating (the same clock time wherever it is read).
typedef IcsTimeKind = ({bool date, bool utc, String? zone});

const icsDateKind = (date: true, utc: false, zone: null), icsUtcKind = (date: false, utc: true, zone: null);

/// The way [line] (a DTSTART) is written.
IcsTimeKind icsKindOf(IcsLine line) {
  final v = line.value.trim();
  if (line.params['VALUE']?.toUpperCase() == 'DATE' || v.length == 8) return icsDateKind;
  if (v.toUpperCase().endsWith('Z')) return icsUtcKind;
  return (date: false, utc: false, zone: line.params['TZID']);
}

/// [at] (on this device's clock) written as [kind] says: `;VALUE=DATE:20261202`,
/// `:20261202T140000Z`, `;TZID=Europe/Rome:20261202T150000` or `:20261202T150000`.
String icsTimeValue(DateTime at, IcsTimeKind kind) {
  String stamp(DateTime d, {bool time = true}) =>
      '${d.year.toString().padLeft(4, '0')}${two(d.month)}${two(d.day)}'
      '${time ? 'T${two(d.hour)}${two(d.minute)}${two(d.second)}' : ''}';
  if (kind.date) return ';VALUE=DATE:${stamp(at, time: false)}';
  if (kind.utc) return ':${stamp(at.toUtc())}Z';
  final zone = kind.zone;
  if (zone == null) return ':${stamp(at)}';
  ensureIcsZones();
  final where = icsZone(zone);
  return ';TZID=$zone:${stamp(where == null ? at : tz.TZDateTime.from(at, where))}';
}

/// A TEXT value escaped (`\\`, `\;`, `\,`, `\n`).
String icsEscape(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll(';', r'\;')
    .replaceAll(',', r'\,')
    .replaceAll(RegExp(r'\r\n|\n|\r'), r'\n');

/// [lines] as an iCalendar text: each folded at 75 octets (a character never cut), CRLF.
String icsFold(Iterable<String> lines) {
  final out = StringBuffer();
  for (final line in lines) {
    var octets = 0, first = true;
    for (final rune in line.runes) {
      final c = String.fromCharCode(rune), n = utf8.encode(c).length;
      if (octets + n > (first ? 75 : 74)) {
        out.write('\r\n ');
        octets = 0;
        first = false;
      }
      out.write(c);
      octets += n;
    }
    out.write('\r\n');
  }
  return out.toString();
}

/// A VEVENT's lines (`BEGIN:VEVENT` … `END:VEVENT`), changed in place: its own properties,
/// never those of a component inside it (an alarm), but where asked.
final class IcsEvent {
  IcsEvent(this.lines);

  final List<String> lines;

  /// The indices of its own lines.
  List<int> get _own {
    final out = <int>[];
    var depth = 0;
    for (var i = 1; i < lines.length - 1; i++) {
      final up = lines[i].toUpperCase();
      if (up.startsWith('BEGIN:')) {
        depth++;
      } else if (up.startsWith('END:')) {
        depth--;
      } else if (depth == 0) {
        out.add(i);
      }
    }
    return out;
  }

  List<int> _named(String name) => [
    for (final i in _own)
      if (icsParse(lines[i])?.name == name) i,
  ];

  IcsLine? one(String name) => switch (_named(name)) {
    [final i, ...] => icsParse(lines[i]),
    _ => null,
  };

  List<IcsLine> all(String name) => [for (final i in _named(name)) ?icsParse(lines[i])];

  /// Property [name] as [line] (null: taken away): the first in its place, others gone.
  void set(String name, String? line) {
    final at = _named(name);
    for (final i in at.skip(1).toList().reversed) {
      lines.removeAt(i);
    }
    if (at.isEmpty) {
      if (line != null) add(line);
    } else if (line == null) {
      lines.removeAt(at.first);
    } else {
      lines[at.first] = line;
    }
  }

  /// [line] added after its own properties (before an alarm).
  void add(String line) {
    final nested = lines.indexWhere((l) => l.toUpperCase().startsWith('BEGIN:'), 1);
    lines.insert(nested < 0 ? lines.length - 1 : nested, line);
  }

  /// Its alarms taken away.
  void removeAlarms() {
    for (var i = lines.length - 2; i > 0; i--) {
      if (lines[i].toUpperCase() != 'END:VALARM') continue;
      final begin = lines.lastIndexWhere((l) => l.toUpperCase() == 'BEGIN:VALARM', i);
      if (begin > 0) {
        lines.removeRange(begin, i + 1);
        i = begin;
      }
    }
  }

  /// An alarm [minutes] before its start.
  void addAlarm(int minutes, String title) => lines.insertAll(lines.length - 1, [
    'BEGIN:VALARM',
    'ACTION:DISPLAY',
    'DESCRIPTION:${icsEscape(title)}',
    'TRIGGER:-PT${minutes}M',
    'END:VALARM',
  ]);

  /// The time [name] holds, on this device's clock.
  DateTime? time(String name) => switch (one(name)) {
    final l? => icsTime(l.value, l.params['TZID'], null)?.at,
    null => null,
  };

  /// Its version number raised (SEQUENCE), its stamps set to [now].
  void touch(DateTime now, {bool newVersion = false}) {
    final stamp = icsTimeValue(now, icsUtcKind);
    set('DTSTAMP', 'DTSTAMP$stamp');
    set('LAST-MODIFIED', 'LAST-MODIFIED$stamp');
    if (newVersion) {
      set('SEQUENCE', 'SEQUENCE:${(int.tryParse(one('SEQUENCE')?.value.trim() ?? '') ?? 0) + 1}');
    }
  }
}

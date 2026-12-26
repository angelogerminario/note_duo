import 'package:timezone/timezone.dart' as tz;

import 'days.dart';
import 'ics_lines.dart';
import 'repeat.dart' show weekdayCode;

// A zone's VTIMEZONE (RFC 5545 §3.6.5), for an event written in it: its standard and summer
// offsets with the yearly rule that switches between them, read from the zone's changes in
// [year]; a zone without summer time has one offset.

/// [zone]'s VTIMEZONE lines as of [year]; null for a zone the database doesn't know.
List<String>? vtimezone(String zone, int year) {
  ensureIcsZones();
  final where = icsZone(zone);
  if (where == null) return null;
  final changes = _changes(where, year);
  final out = ['BEGIN:VTIMEZONE', 'TZID:$zone'];
  if (changes.isEmpty) {
    final z = where.timeZone(DateTime.utc(year).millisecondsSinceEpoch);
    final offset = _offset(z.offset.inMilliseconds);
    out.addAll([
      'BEGIN:STANDARD',
      'DTSTART:19700101T000000',
      'TZOFFSETFROM:$offset',
      'TZOFFSETTO:$offset',
      if (z.abbreviation.isNotEmpty) 'TZNAME:${z.abbreviation}',
      'END:STANDARD',
    ]);
  } else {
    for (final c in changes) {
      // The wall time it switches at, on the clock before the switch.
      final wall = DateTime.fromMillisecondsSinceEpoch(c.at + c.from, isUtc: true);
      final kind = c.dst ? 'DAYLIGHT' : 'STANDARD';
      out.addAll([
        'BEGIN:$kind',
        'DTSTART:${wall.year}${two(wall.month)}${two(wall.day)}T${two(wall.hour)}${two(wall.minute)}${two(wall.second)}',
        'RRULE:FREQ=YEARLY;BYMONTH=${wall.month};BYDAY=${_nth(wall)}${weekdayCode(wall.weekday)}',
        'TZOFFSETFROM:${_offset(c.from)}',
        'TZOFFSETTO:${_offset(c.to)}',
        if (c.name.isNotEmpty) 'TZNAME:${c.name}',
        'END:$kind',
      ]);
    }
  }
  out.add('END:VTIMEZONE');
  return out;
}

typedef _Change = ({int at, int from, int to, bool dst, String name});

/// The moments in [year] the zone's offset changes (ms since the epoch), found a day at a
/// time, then to the minute.
List<_Change> _changes(tz.Location where, int year) {
  int offsetAt(int ms) => where.timeZone(ms).offset.inMilliseconds;
  final out = <_Change>[];
  var t = DateTime.utc(year).millisecondsSinceEpoch;
  final end = DateTime.utc(year + 1).millisecondsSinceEpoch;
  const day = Duration.millisecondsPerDay, minute = Duration.millisecondsPerMinute;
  while (t < end) {
    final next = t + day;
    if (offsetAt(t) != offsetAt(next)) {
      var lo = t, hi = next;
      while (hi - lo > minute) {
        final mid = lo + (hi - lo) ~/ 2;
        if (offsetAt(mid) == offsetAt(lo)) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
      final z = where.timeZone(hi);
      out.add((at: hi, from: offsetAt(lo), to: z.offset.inMilliseconds, dst: z.isDst, name: z.abbreviation));
    }
    t = next;
  }
  return out;
}

/// Which of its month's weekdays [d] is: 1–4, or -1 for the last.
int _nth(DateTime d) {
  final daysInMonth = DateTime.utc(d.year, d.month + 1, 0).day;
  return d.day + 7 > daysInMonth ? -1 : (d.day - 1) ~/ 7 + 1;
}

/// `+0100`, `-0430`.
String _offset(int ms) {
  final minutes = ms ~/ Duration.millisecondsPerMinute;
  final a = minutes.abs();
  return '${minutes < 0 ? '-' : '+'}${two(a ~/ 60)}${two(a % 60)}';
}

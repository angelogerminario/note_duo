import 'package:timezone/timezone.dart' as tz;

import 'days.dart';
import 'event.dart';
import 'ics_lines.dart';
import 'repeat.dart';

/// A calendar read from an iCalendar feed (RFC 5545: a subscription's `.ics`, FILE_FORMATS.md
/// "Subscriptions"): the name it gives itself (`X-WR-CALNAME`) and its events, read-only, in the
/// calendar [readIcs] is given. Times are this device's: a time in a zone (`TZID`) or in UTC
/// comes to the device's clock, one with neither (floating) stays as written.
typedef IcsFeed = ({String? name, List<CalEvent> events});

/// [text]'s events as calendar [calendar]'s: each `VEVENT` an event (its id
/// `<calendar>/<UID>`), a series with its `RRULE` (planner's own repeats where one fits),
/// `EXDATE`s left out, a day changed on its own (`RECURRENCE-ID`) an event of its own naming its
/// series, which skips that day; cancelled ones left out. Heavy for a big feed: run it off the
/// UI isolate.
IcsFeed readIcs(String text, {required String calendar}) {
  ensureIcsZones();
  String? name, zone;
  final events = <List<IcsLine>>[];
  final stack = <String>[];
  List<IcsLine>? current;
  for (final raw in icsUnfold(text)) {
    final line = icsParse(raw);
    if (line == null) continue;
    if (line.name == 'BEGIN') {
      stack.add(line.value.toUpperCase());
      if (stack.last == 'VEVENT') events.add(current = []);
    } else if (line.name == 'END') {
      if (stack.isNotEmpty) stack.removeLast();
      current = null;
    } else if (stack.length == 2 && stack.last == 'VEVENT') {
      current?.add(line);
    } else if (stack.length == 1) {
      if (line.name == 'X-WR-CALNAME') name = icsText(line.value).trim();
      if (line.name == 'X-WR-TIMEZONE') zone = line.value.trim();
    }
  }
  final fallback = zone == null ? null : icsZone(zone);
  final read = [for (final lines in events) ?_Read.of(lines, fallback)];
  return (name: name == null || name.isEmpty ? null : name, events: _link(read, calendar));
}

/// A subscription's link as fetched: `webcal://` (and `webcals://`) over https, a link without a
/// scheme as https; null for one that isn't a web link.
Uri? feedUri(String text) {
  var t = text.trim();
  if (t.isEmpty) return null;
  final lower = t.toLowerCase();
  if (lower.startsWith('webcals://')) t = 'https://${t.substring(10)}';
  if (lower.startsWith('webcal://')) t = 'https://${t.substring(9)}';
  if (!t.contains('://')) t = 'https://$t';
  final uri = Uri.tryParse(t);
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http') || uri.host.isEmpty) return null;
  return uri;
}

final _duration = RegExp(r'^([+-])?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$');

Duration? _length(String value) {
  final m = _duration.firstMatch(value.trim());
  if (m == null) return null;
  int n(int i) => int.parse(m[i] ?? '0');
  final d = Duration(days: n(2) * 7 + n(3), hours: n(4), minutes: n(5), seconds: n(6));
  return m[1] == '-' ? -d : d;
}

/// An RRULE's UTC `UNTIL` on the device's clock, still marked `Z`: planner's repeats count a
/// series' times on its own clock read as UTC ([RuleDays]), so its last time stays in.
String _localUntil(
  String rule,
) => rule.replaceAllMapped(RegExp(r'UNTIL=(\d{8}T\d{6})Z', caseSensitive: false), (m) {
  final at = icsTime('${m[1]}Z', null, null)!.at;
  return 'UNTIL=${at.year}${two(at.month)}${two(at.day)}T${two(at.hour)}${two(at.minute)}${two(at.second)}Z';
});

// Events.

/// A `VEVENT` as read, before series and their changed days are linked.
final class _Read {
  _Read(this.uid, this.event, this.recurrence, {required this.cancelled});

  final String? uid;
  final CalEvent event;

  /// The day of its series it changes (`RECURRENCE-ID`), on the device's clock.
  final DateTime? recurrence;
  final bool cancelled;

  static _Read? of(List<IcsLine> lines, tz.Location? fallback) {
    IcsLine? one(String name) => lines.where((l) => l.name == name).firstOrNull;
    String? text(String name) => switch (one(name)?.value) {
      final v? when v.trim().isNotEmpty => icsText(v).trim(),
      _ => null,
    };
    ({DateTime at, bool date})? time(IcsLine? l) =>
        l == null ? null : icsTime(l.value, l.params['TZID'], fallback);

    final start = time(one('DTSTART'));
    if (start == null) return null;
    final allDay = start.date || one('DTSTART')!.params['VALUE']?.toUpperCase() == 'DATE';
    final length = one('DURATION') == null ? null : _length(one('DURATION')!.value);
    var end = time(one('DTEND'))?.at ?? (length == null ? start.at : start.at.add(length));
    // An all-day event's end is the day after its last (exclusive); the calendar keeps the last.
    if (allDay) {
      end = dayOnly(end).isAfter(start.at) ? dayOnly(end).subtract(const Duration(days: 1)) : start.at;
    }
    if (end.isBefore(start.at)) end = start.at;

    final skipped = <DateTime>{
      for (final l in lines.where((l) => l.name == 'EXDATE'))
        for (final v in l.value.split(','))
          if (icsTime(v, l.params['TZID'], fallback)?.at case final at?) dayOnly(at),
    };
    final rule = switch (text('RRULE')) {
      final r? => readRule(_localUntil(r), start.at),
      null => null,
    };
    final recurrence = time(one('RECURRENCE-ID'))?.at;
    return _Read(
      text('UID'),
      CalEvent(
        id: '',
        calendar: '',
        title: text('SUMMARY') ?? 'Untitled',
        start: allDay ? dayOnly(start.at) : start.at,
        end: allDay ? dayOnly(end) : end,
        allDay: allDay,
        repeat: recurrence == null ? rule?.repeat ?? Repeat.never : Repeat.never,
        days: recurrence == null ? rule?.days ?? const {} : const {},
        rule: recurrence == null ? rule?.rule : null,
        until: recurrence == null ? rule?.until : null,
        skipped: skipped,
        location: text('LOCATION'),
        link: text('URL') ?? text('X-GOOGLE-CONFERENCE'),
        notes: text('DESCRIPTION'),
      ),
      recurrence == null ? null : dayOnly(recurrence),
      cancelled: text('STATUS')?.toUpperCase() == 'CANCELLED',
    );
  }
}

/// The events with their ids in [calendar]; each series skipping its changed days, which name it.
List<CalEvent> _link(List<_Read> read, String calendar) {
  final ids = <String>{};
  String idOf(String base) {
    var id = base;
    for (var n = 2; !ids.add(id); n++) {
      id = '$base#$n';
    }
    return id;
  }

  String uidOf(_Read r, int i) => r.uid ?? 'event-$i';
  final series = <String, _Read>{
    for (final (i, r) in read.indexed)
      if (r.recurrence == null && !r.cancelled) uidOf(r, i): r,
  };
  final changed = <String, Set<DateTime>>{};
  for (final (i, r) in read.indexed) {
    if (r.recurrence case final day? when series.containsKey(uidOf(r, i))) {
      changed.putIfAbsent(uidOf(r, i), () => {}).add(day);
    }
  }
  final seriesIds = <String, String>{};
  final out = <CalEvent>[];
  for (final (i, r) in read.indexed) {
    if (r.recurrence != null || r.cancelled) continue;
    final uid = uidOf(r, i), id = idOf('$calendar/$uid');
    seriesIds[uid] = id;
    out.add(r.event.copyWith(id: id, calendar: calendar, skipped: {...r.event.skipped, ...?changed[uid]}));
  }
  for (final (i, r) in read.indexed) {
    final day = r.recurrence;
    if (day == null || r.cancelled) continue;
    final uid = uidOf(r, i);
    out.add(
      r.event.copyWith(id: idOf('$calendar/$uid@${isoDay(day)}'), calendar: calendar, series: seriesIds[uid]),
    );
  }
  return out;
}

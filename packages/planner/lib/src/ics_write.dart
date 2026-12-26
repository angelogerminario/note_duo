import 'days.dart';
import 'event.dart';
import 'ics_event.dart';
import 'ics_lines.dart';
import 'ics_zone.dart';
import 'repeat.dart';
import 'rule_times.dart';

// Calendar objects written back to a CalDAV server (internal 1128): a new event's whole text;
// a change as the few lines it touches, everything else in the object (guests, alarms set in
// other apps, their own properties, a series' changed days) kept as the server had it.

/// What a write does to a calendar object: its new `text` (null: the object goes away), and
/// `added`, a new object: the later times of a series split by a change to them and the ones
/// after (under a new UID).
typedef IcsWrite = ({String? text, String? added});

const _head = ['BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//Note Duo//Calendar//EN', 'CALSCALE:GREGORIAN'];

/// [e] as a new calendar object with [uid]: its times in [zone] (with the zone's VTIMEZONE)
/// when given and known, else in UTC; an all-day event's as dates.
String icsNewEvent(CalEvent e, {required String uid, required DateTime now, String? zone}) {
  final timezone = e.allDay || zone == null ? null : vtimezone(zone, e.start.year);
  final kind = e.allDay
      ? icsDateKind
      : (timezone == null ? icsUtcKind : (date: false, utc: false, zone: zone));
  final ev = IcsEvent(['BEGIN:VEVENT', 'UID:$uid', 'END:VEVENT'])
    ..add('CREATED${icsTimeValue(now, icsUtcKind)}')
    ..touch(now);
  _setTimes(ev, e, kind);
  ev.add('SUMMARY:${icsEscape(e.title)}');
  if (e.repeats) {
    ev.add(
      'RRULE:${_withUntil(ruleFor(e.repeat, e.start, until: e.until, days: e.days, rule: e.rule), kind)}',
    );
  }
  if (e.location case final l? when l.isNotEmpty) ev.add('LOCATION:${icsEscape(l)}');
  if (e.notes case final n? when n.isNotEmpty) ev.add('DESCRIPTION:${icsEscape(n)}');
  if (e.link case final u? when u.isNotEmpty) ev.add('URL:${_oneLine(u)}');
  if (e.reminder case final m?) ev.addAlarm(m, e.title);
  return icsFold([..._head, ...?timezone, ...ev.lines, 'END:VCALENDAR']);
}

/// Event [uid] of [text] changed from [was] to [now]. [occurrence]: for a repeating event, the
/// time changed (when its series first had it; a changed day's, its day), alone or with the
/// ones after it ([following]; from the first, the whole series); [was] is it as it showed
/// then. Null: the event as a whole. Only what differs between [was] and [now] is written.
IcsWrite icsChange(
  String text, {
  required String uid,
  required CalEvent was,
  required CalEvent now,
  DateTime? occurrence,
  bool following = false,
  required DateTime stamp,
  String? newUid,
}) {
  final cal = _Calendar(text);
  final master = cal.master(uid);
  final override = occurrence == null ? null : cal.overrideOn(uid, occurrence);
  if (occurrence == null || master == null || !_repeats(master)) {
    final target = override ?? master;
    if (target == null) throw ArgumentError('No event $uid in the calendar object.');
    _apply(target, was, now, stamp, rule: override == null);
    return (text: cal.text(), added: null);
  }
  final first = master.time('DTSTART');
  if (!following) {
    _apply(override ?? cal.addOverride(master, occurrence, was), was, now, stamp);
    return (text: cal.text(), added: null);
  }
  final delta = now.start.difference(was.start);
  if (first == null || !occurrence.isAfter(first)) {
    _apply(master, was, now, stamp, rule: true);
    _shift(master, cal.overrides(uid), delta);
    return (text: cal.text(), added: null);
  }
  // The series split: its times before stay; the later ones become a series of their own.
  final kind = icsKindOf(master.one('DTSTART')!);
  final rule = master.one('RRULE')?.value ?? '';
  final laterUid = newUid ?? '$uid-${isoDay(occurrence)}';
  final later = IcsEvent([...master.lines])
    ..set('UID', 'UID:$laterUid')
    ..set('CREATED', 'CREATED${icsTimeValue(stamp, icsUtcKind)}')
    ..set('EXDATE', null);
  _setTimes(later, was, kind);
  later.set('RRULE', 'RRULE:${_remaining(rule, first, occurrence)}');
  _apply(later, was, now, stamp);
  final (before, after) = _exdates(master, occurrence);
  master.set('EXDATE', null);
  for (final l in before) {
    master.add(l);
  }
  for (final l in after) {
    later.add(l);
  }
  master
    ..set('RRULE', 'RRULE:${_until(rule, occurrence, kind)}')
    ..touch(stamp, newVersion: true);
  final moved = [
    for (final o in cal.overrides(uid))
      if (!o.time('RECURRENCE-ID')!.isBefore(occurrence)) o,
  ];
  for (final o in moved) {
    cal.remove(o);
    o.set('UID', 'UID:$laterUid');
  }
  _shift(later, moved, delta);
  final added = icsFold([
    ..._head,
    ...cal.zones,
    ...later.lines,
    for (final o in moved) ...o.lines,
    'END:VCALENDAR',
  ]);
  return (text: cal.text(), added: added);
}

/// Event [uid] of [text] deleted: as a whole ([occurrence] null), or at [occurrence] alone or
/// with the ones after it ([following]); null text: nothing is left of the object.
IcsWrite icsDelete(
  String text, {
  required String uid,
  DateTime? occurrence,
  bool following = false,
  required DateTime stamp,
}) {
  final cal = _Calendar(text);
  final master = cal.master(uid);
  final override = occurrence == null ? null : cal.overrideOn(uid, occurrence);
  final first = master?.time('DTSTART');
  if (occurrence == null ||
      (master != null && !_repeats(master)) ||
      (following && (first == null || !occurrence.isAfter(first)))) {
    cal.removeAll(uid);
  } else if (master == null) {
    if (override != null) cal.remove(override);
  } else {
    final kind = icsKindOf(master.one('DTSTART')!);
    final original = override?.time('RECURRENCE-ID') ?? occurrence;
    if (following) {
      final (before, _) = _exdates(master, original);
      master
        ..set('EXDATE', null)
        ..set('RRULE', 'RRULE:${_until(master.one('RRULE')?.value ?? '', original, kind)}');
      for (final l in before) {
        master.add(l);
      }
      for (final o in cal.overrides(uid)) {
        if (!o.time('RECURRENCE-ID')!.isBefore(original)) cal.remove(o);
      }
    } else {
      if (override != null) cal.remove(override);
      master.add('EXDATE${icsTimeValue(original, kind)}');
    }
    master.touch(stamp, newVersion: true);
  }
  return (text: cal.events.isEmpty ? null : cal.text(), added: null);
}

// MARK: Changes

bool _repeats(IcsEvent e) => e.one('RRULE') != null || e.one('RDATE') != null;

/// [e]'s start and end written as [kind]: an all-day one's end the day after its last.
void _setTimes(IcsEvent ev, CalEvent e, IcsTimeKind kind) {
  final end = e.allDay ? dayOnly(e.end).add(const Duration(days: 1)) : e.end;
  ev
    ..set('DTSTART', 'DTSTART${icsTimeValue(e.allDay ? dayOnly(e.start) : e.start, kind)}')
    ..set('DTEND', 'DTEND${icsTimeValue(e.allDay ? DateTime(end.year, end.month, end.day) : end, kind)}')
    ..set('DURATION', null);
}

/// What differs between [was] and [now] written into [ev]; false when nothing does. [rule]:
/// [ev] is a whole event or series, whose repeat changes too (never a changed day's).
bool _apply(IcsEvent ev, CalEvent was, CalEvent now, DateTime stamp, {bool rule = false}) {
  var changed = false, timed = false;
  void text(String name, String? before, String? after, {bool escape = true}) {
    if ((before ?? '') == (after ?? '')) return;
    ev.set(
      name,
      after == null || after.isEmpty ? null : '$name:${escape ? icsEscape(after) : _oneLine(after)}',
    );
    changed = true;
  }

  text('SUMMARY', was.title, now.title);
  text('LOCATION', was.location, now.location);
  text('DESCRIPTION', was.notes, now.notes);
  text('URL', was.link, now.link, escape: false);
  if (was.start != now.start || was.end != now.end || was.allDay != now.allDay) {
    // Timed again from all day: in UTC (its zone, if any, was the series' dates').
    final kind = now.allDay ? icsDateKind : (was.allDay ? icsUtcKind : icsKindOf(ev.one('DTSTART')!));
    _setTimes(ev, now, kind);
    changed = timed = true;
  }
  if (rule &&
      (was.repeat != now.repeat ||
          was.until != now.until ||
          was.rule != now.rule ||
          was.days.length != now.days.length ||
          !was.days.containsAll(now.days))) {
    final kind = icsKindOf(ev.one('DTSTART')!);
    ev.set(
      'RRULE',
      now.repeats
          ? 'RRULE:${_withUntil(ruleFor(now.repeat, now.start, until: now.until, days: now.days, rule: now.rule), kind)}'
          : null,
    );
    changed = timed = true;
  }
  if (was.reminder != now.reminder) {
    ev.removeAlarms();
    if (now.reminder case final m?) ev.addAlarm(m, now.title);
    changed = true;
  }
  if (changed) ev.touch(stamp, newVersion: timed);
  return changed;
}

/// A series moved by [delta]: its left-out times and its changed days' RECURRENCE-IDs with it.
void _shift(IcsEvent series, List<IcsEvent> overrides, Duration delta) {
  if (delta == Duration.zero) return;
  final kept = [
    for (final l in series.all('EXDATE'))
      for (final v in l.value.split(','))
        if (icsTime(v, l.params['TZID'], null)?.at case final at?)
          'EXDATE${icsTimeValue(at.add(delta), _kindOfLine(l, v))}',
  ];
  series.set('EXDATE', null);
  for (final l in kept) {
    series.add(l);
  }
  for (final o in overrides) {
    final id = o.one('RECURRENCE-ID')!, at = o.time('RECURRENCE-ID')!;
    o.set('RECURRENCE-ID', 'RECURRENCE-ID${icsTimeValue(at.add(delta), icsKindOf(id))}');
  }
}

IcsTimeKind _kindOfLine(IcsLine l, String value) => icsKindOf((name: l.name, params: l.params, value: value));

/// [ev]'s EXDATE lines split at [at]: those before it, those at it or after.
(List<String>, List<String>) _exdates(IcsEvent ev, DateTime at) {
  final before = <String>[], after = <String>[];
  for (final l in ev.all('EXDATE')) {
    for (final v in l.value.split(',')) {
      final t = icsTime(v, l.params['TZID'], null)?.at;
      if (t == null) continue;
      (t.isBefore(at) ? before : after).add('EXDATE${icsTimeValue(t, _kindOfLine(l, v))}');
    }
  }
  return (before, after);
}

/// [rule] ending before [at]'s day: its COUNT and UNTIL replaced by the end of the day before
/// (a date for all-day events; floating for a floating series, RFC 5545 §3.3.10; else in UTC).
/// A rule with several times a day loses that day's earlier ones too.
String _until(String rule, DateTime at, IcsTimeKind kind) {
  final parts = [
    for (final p in rule.split(';'))
      if (p.isNotEmpty && !RegExp(r'^(COUNT|UNTIL)=', caseSensitive: false).hasMatch(p)) p,
  ];
  final day = dayOnly(at).subtract(const Duration(days: 1));
  final end = DateTime(day.year, day.month, day.day, 23, 59, 59);
  final last = icsTimeValue(
    kind.date ? day : end,
    kind.date || (!kind.utc && kind.zone == null) ? kind : icsUtcKind,
  );
  return [...parts, 'UNTIL=${last.substring(last.indexOf(':') + 1)}'].join(';');
}

/// A link as a line of its own can hold it: a line break in it would start a line of ours.
String _oneLine(String link) => link.replaceAll(RegExp(r'[\x00-\x1f\x7f]'), '');

/// [rule] for the later times of a series split at [at]: a COUNT less the times before.
String _remaining(String rule, DateTime first, DateTime at) {
  final count = RegExp(r'COUNT=(\d+)', caseSensitive: false).firstMatch(rule);
  if (count == null) return rule;
  var before = 0;
  try {
    DateTime wall(DateTime d) => DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second);
    if (readRecurrence(rule) case final r?) {
      before = ruleTimes(r, wall(first)).takeWhile((t) => t.isBefore(wall(at))).length;
    }
  } on Object {
    before = 0;
  }
  final left = ((int.tryParse(count[1]!) ?? 1 << 30) - before).clamp(1, 1 << 30);
  return rule.replaceFirst(count[0]!, 'COUNT=$left');
}

/// A date's UNTIL in a rule of timed events: the end of that day on this device, in UTC.
String _withUntil(String rule, IcsTimeKind kind) {
  if (kind.date) return rule;
  return rule.replaceAllMapped(RegExp(r'UNTIL=(\d{4})(\d{2})(\d{2})(?![T\d])'), (m) {
    final end = DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!), 23, 59, 59);
    final v = icsTimeValue(end, icsUtcKind);
    return 'UNTIL=${v.substring(1)}';
  });
}

// MARK: The object

/// A calendar object's lines: its VEVENTs (directly in its VCALENDAR) to change, the rest
/// kept as it is.
final class _Calendar {
  _Calendar(String text) {
    final lines = icsUnfold(text);
    var depth = 0;
    List<String>? event;
    for (final line in lines) {
      final up = line.toUpperCase();
      if (event != null) {
        event.add(line);
        if (up.startsWith('BEGIN:')) depth++;
        if (up.startsWith('END:')) depth--;
        if (depth == 1) {
          _parts.add(IcsEvent(event));
          event = null;
        }
        continue;
      }
      if (depth == 1 && up == 'BEGIN:VEVENT') {
        event = [line];
        depth = 2;
        continue;
      }
      if (up.startsWith('BEGIN:')) depth++;
      if (up.startsWith('END:')) depth--;
      _parts.add(line);
    }
  }

  final _parts = <Object>[];

  Iterable<IcsEvent> get events => _parts.whereType<IcsEvent>();

  Iterable<IcsEvent> _of(String uid) => events.where((e) => e.one('UID')?.value.trim() == uid);

  IcsEvent? master(String uid) => _of(uid).where((e) => e.one('RECURRENCE-ID') == null).firstOrNull;

  List<IcsEvent> overrides(String uid) => [
    for (final e in _of(uid))
      if (e.one('RECURRENCE-ID') != null) e,
  ];

  /// The changed day of [uid]'s series that was [at]'s day.
  IcsEvent? overrideOn(String uid, DateTime at) {
    for (final e in overrides(uid)) {
      final t = e.time('RECURRENCE-ID');
      if (t != null && dayOnly(t) == dayOnly(at)) return e;
    }
    return null;
  }

  /// A changed day of [master]'s series at [at], [was] its time, after the series' events.
  IcsEvent addOverride(IcsEvent master, DateTime at, CalEvent was) {
    final kind = icsKindOf(master.one('DTSTART')!);
    final o = IcsEvent([...master.lines]);
    for (final name in const ['RRULE', 'RDATE', 'EXDATE', 'EXRULE']) {
      o.set(name, null);
    }
    o.set('RECURRENCE-ID', 'RECURRENCE-ID${icsTimeValue(at, kind)}');
    _setTimes(o, was, kind);
    final uid = master.one('UID')!.value.trim();
    _parts.insert(_parts.indexOf(_of(uid).last) + 1, o);
    return o;
  }

  void remove(IcsEvent e) => _parts.remove(e);

  void removeAll(String uid) => _parts.removeWhere((p) => p is IcsEvent && p.one('UID')?.value.trim() == uid);

  /// Its VTIMEZONE components' lines.
  List<String> get zones {
    final out = <String>[];
    var inZone = false;
    for (final p in _parts.whereType<String>()) {
      if (p.toUpperCase() == 'BEGIN:VTIMEZONE') inZone = true;
      if (inZone) out.add(p);
      if (p.toUpperCase() == 'END:VTIMEZONE') inZone = false;
    }
    return out;
  }

  String text() => icsFold([
    for (final p in _parts) ...(p is IcsEvent ? p.lines : [p as String]),
  ]);
}

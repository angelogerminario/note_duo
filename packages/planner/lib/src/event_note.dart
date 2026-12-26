import 'package:obsidian_md/obsidian_md.dart';

import 'days.dart';
import 'event.dart';
import 'repeat.dart';
import 'urgency.dart';

// An event's note in Full Calendar's "Full Note" format (FILE_FORMATS.md "Events"): read
// leniently, written as the plugin writes it, edited as slices of its frontmatter.

/// The event [text] (the note at [path], in the calendar [calendar]) holds, or null when it
/// isn't one (no `date`, `daysOfWeek` or `startDate` and `rrule`, or a value that can't be read).
CalEvent? readEvent(String text, {required String path, required String calendar}) {
  final end = frontmatterEnd(text);
  if (end == null) return null;
  final props = <String, PropertyValue>{};
  for (final p in parseFrontmatter(text.substring(0, end), 0)) {
    props.putIfAbsent(p.key, () => p.value);
  }
  final declared = _text(props['type'])?.toLowerCase();
  final type = switch (declared) {
    'single' || 'recurring' || 'rrule' => declared!,
    _ when props['date'] != null && props['date'] is! NullValue => 'single',
    _ when props['daysOfWeek'] is ListValue || _text(props['daysOfWeek']) != null => 'recurring',
    _ when _text(props['rrule']) != null => 'rrule',
    _ => null,
  };
  if (type == null) return null;
  final startTime = _time(props['startTime']), endTime = _time(props['endTime']);
  final allDay = _bool(props['allDay']) ?? startTime == null;
  final timed = !allDay && startTime != null;
  final body = text.substring(end).trim();

  DateTime at(DateTime day, int minutes) => DateTime(day.year, day.month, day.day, 0, minutes);
  // A timed time's end from its first day: endTime that day, the next when it is earlier.
  DateTime endOf(DateTime first, DateTime start, DateTime? endDay) {
    if (endTime == null) return start.add(const Duration(hours: 1));
    var e = at(endDay ?? first, endTime);
    if (endDay == null && !e.isAfter(start)) e = at(addDays(first, 1), endTime);
    return e.isBefore(start) ? start.add(const Duration(hours: 1)) : e;
  }

  late DateTime start, last;
  var repeat = Repeat.never;
  Set<int> days = const {};
  String? rule;
  DateTime? until;
  Set<DateTime> skipped = const {};
  switch (type) {
    case 'single':
      final day = _day(props['date']);
      if (day == null) return null;
      final endDay = _day(props['endDate']);
      start = timed ? at(day, startTime) : day;
      last = timed
          ? endOf(day, start, endDay)
          : (endDay != null && endDay.isAfter(day) ? addDays(endDay, -1) : day);
    case 'recurring':
      final letters = switch (props['daysOfWeek']) {
        ListValue(:final items) => items,
        final v => (_text(v) ?? '').split(RegExp(r'[,\s]+')),
      };
      days = {for (final l in letters) ?weekdayOfLetter(l)};
      if (days.isEmpty) return null;
      var first = _day(props['startRecur']) ?? DateTime(2000, 1, 3);
      while (!days.contains(first.weekday)) {
        first = addDays(first, 1);
      }
      if (_day(props['endRecur']) case final e?) until = addDays(e, -1);
      repeat = days.length == 7
          ? Repeat.daily
          : days.length == 5 && days.containsAll(workDays)
          ? Repeat.weekdays
          : days.length == 1
          ? Repeat.weekly
          : Repeat.custom;
      if (repeat != Repeat.custom) days = const {};
      start = timed ? at(first, startTime) : first;
      last = timed ? endOf(first, start, null) : first;
    case 'rrule':
      final first = _day(props['startDate']) ?? _day(props['date']);
      final text = _text(props['rrule']);
      if (first == null || text == null) return null;
      start = timed ? at(first, startTime) : first;
      final read = readRule(text, start);
      if (read == null) return null;
      (repeat, until, days, rule) = (read.repeat, read.until, read.days, read.rule);
      skipped = {
        for (final s in switch (props['skipDates']) {
          ListValue(:final items) => items,
          final v => [?_text(v)],
        })
          ?parseDay(s),
      };
      last = timed ? endOf(first, start, null) : first;
  }
  final name = path.split('/').last.replaceFirst(RegExp(r'\.md$'), '');
  return CalEvent(
    id: path,
    calendar: calendar,
    title: _text(props['title']) ?? _titleOf(name),
    start: start,
    end: last,
    allDay: !timed,
    repeat: repeat,
    days: days,
    rule: rule,
    until: until,
    skipped: skipped,
    series: _seriesPath(_text(props['series']), path),
    color: _text(props['color']),
    location: _text(props['location']),
    link: _text(props['link']),
    notes: body.isEmpty ? null : body,
    reminder: switch (props['reminder']) {
      NumberValue(:final value) => value.round(),
      final v => int.tryParse(_text(v) ?? ''),
    },
    urgency: Urgency.named(_text(props['urgency'])),
    type: type,
  );
}

/// The keys the app writes, in the order a new note has them; the others are left alone.
const eventKeys = [
  'title', 'allDay', 'type', 'date', 'daysOfWeek', 'startRecur', 'endRecur', 'startDate', //
  'rrule', 'skipDates', 'startTime', 'endDate', 'endTime', 'color', 'location', 'link', //
  'reminder', 'urgency', 'series',
];

/// [e]'s properties as its note has them: each key's value as written, null when it has none.
Map<String, String?> eventProperties(CalEvent e) {
  final type = e.noteType, timed = !e.allDay;
  final over = timed ? !sameDay(e.start, e.end) : e.end.isAfter(e.start);
  return {
    'title': yamlText(e.title),
    'allDay': '${e.allDay}',
    'type': type,
    'date': type == 'single' ? isoDay(e.start) : null,
    'daysOfWeek': type == 'recurring' ? '[${lettersOf(e.weekdays).join(', ')}]' : null,
    'startRecur': type == 'recurring' ? isoDay(e.start) : null,
    'endRecur': type == 'recurring' && e.until != null ? isoDay(addDays(e.until!, 1)) : null,
    'startDate': type == 'rrule' ? isoDay(e.start) : null,
    'rrule': type == 'rrule' ? ruleFor(e.repeat, e.start, until: e.until, days: e.days, rule: e.rule) : null,
    'skipDates': type == 'rrule' ? '[${([...e.skipped]..sort()).map(isoDay).join(', ')}]' : null,
    'startTime': timed ? hhmm(e.start) : null,
    'endDate': type == 'single' && over ? isoDay(timed ? e.end : addDays(e.end, 1)) : null,
    'endTime': timed ? hhmm(e.end) : null,
    'color': e.color == null ? null : yamlText(e.color!),
    'location': e.location == null || e.location!.trim().isEmpty ? null : yamlText(e.location!),
    'link': e.link == null || e.link!.trim().isEmpty ? null : yamlText(e.link!),
    'reminder': e.reminder?.toString(),
    'urgency': e.urgency?.name,
    'series': e.series == null ? null : '"[[${e.series!.replaceFirst(RegExp(r'\.md$'), '')}]]"',
  };
}

/// A new event's note.
String eventNote(CalEvent e) {
  final props = eventProperties(e);
  final notes = e.notes?.trim() ?? '';
  return '---\n${[for (final k in eventKeys)
    if (props[k] case final v?) '$k: $v\n'].join()}---\n${notes.isEmpty ? '' : '\n$notes\n'}';
}

/// The edits taking [text], the note [before] was read from, to [after]: the lines of the keys
/// that changed, the body when the notes did; every other byte stays.
List<TextEdit> eventEdits(String text, CalEvent before, CalEvent after) {
  final end = frontmatterEnd(text);
  if (end == null) return [TextEdit(SourceRange(0, 0), eventNote(after))];
  final present = <String, Property>{};
  for (final p in parseFrontmatter(text.substring(0, end), 0)) {
    present.putIfAbsent(p.key, () => p);
  }
  final old = eventProperties(before), now = eventProperties(after);
  final edits = <TextEdit>[];
  final inserts = <int, StringBuffer>{};
  final opening = text.indexOf('\n') + 1;
  for (var i = 0; i < eventKeys.length; i++) {
    final k = eventKeys[i], value = now[k];
    if (value == old[k]) continue;
    final p = present[k];
    if (p != null) {
      if (value == null) {
        final cut = p.range.end < text.length && text.codeUnitAt(p.range.end) == 0x0A ? 1 : 0;
        edits.add(TextEdit(SourceRange(p.range.start, p.range.end + cut), ''));
      } else if (p.range.of(text) != '$k: $value') {
        edits.add(TextEdit(p.range, '$k: $value'));
      }
    } else if (value != null) {
      // After the last key before it (in [eventKeys]' order) the note has, else at the top.
      var at = opening;
      for (var j = i - 1; j >= 0; j--) {
        if (present[eventKeys[j]] case final before?) {
          final nl = text.indexOf('\n', before.range.end);
          at = nl < 0 ? end : nl + 1;
          break;
        }
      }
      if (at > end) at = end;
      (inserts[at] ??= StringBuffer()).write('$k: $value\n');
    }
  }
  for (final MapEntry(:key, :value) in inserts.entries) {
    edits.add(TextEdit(SourceRange.at(key), value.toString()));
  }
  if ((before.notes?.trim() ?? '') != (after.notes?.trim() ?? '')) {
    final notes = after.notes?.trim() ?? '';
    edits.add(TextEdit(SourceRange(end, text.length), notes.isEmpty ? '' : '\n$notes\n'));
  }
  return edits;
}

/// [edits] applied to [text], the last first (at one offset, a cut before an insert).
String applyEdits(String text, List<TextEdit> edits) {
  final sorted = [...edits]
    ..sort(
      (a, b) => b.range.start != a.range.start ? b.range.start - a.range.start : b.range.end - a.range.end,
    );
  var out = text;
  for (final e in sorted) {
    out = out.replaceRange(e.range.start, e.range.end, e.replacement);
  }
  return out;
}

/// [s] as a YAML value: plain when YAML reads it back as the same text, else double-quoted.
String yamlText(String s) {
  final t = s.replaceAll(RegExp(r'[\r\n\t]+'), ' ');
  final plain =
      t.isNotEmpty &&
      t == t.trim() &&
      !RegExp(r'''^[-?:,\[\]{}#&*!|>'"%@`]''').hasMatch(t) &&
      !t.contains(': ') &&
      !t.contains(' #') &&
      !t.endsWith(':') &&
      !RegExp(r'^(true|false|yes|no|on|off|null|~)$', caseSensitive: false).hasMatch(t) &&
      !RegExp(r'^[-+]?(\d[\d_]*)?(\.\d*)?([eE][-+]?\d+)?$').hasMatch(t) &&
      !RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(t) &&
      !RegExp(r'^\d+:\d').hasMatch(t);
  return plain ? t : '"${t.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';
}

String? _text(PropertyValue? v) => switch (v) {
  TextValue(:final text) => text.trim().isEmpty ? null : text.trim(),
  NumberValue(:final value) => value == value.roundToDouble() ? '${value.round()}' : '$value',
  CheckboxValue(:final value) => '$value',
  DateValue(:final date) => date.iso,
  DateTimeValue(:final text) => text,
  ListValue(:final items) => items.isEmpty ? null : items.join(', '),
  NullValue() || null => null,
};

bool? _bool(PropertyValue? v) => switch (v) {
  CheckboxValue(:final value) => value,
  TextValue(:final text) => switch (text.trim().toLowerCase()) {
    'true' || 'yes' => true,
    'false' || 'no' => false,
    _ => null,
  },
  _ => null,
};

DateTime? _day(PropertyValue? v) => switch (v) {
  DateValue(:final date) => parseDay(date.iso),
  TextValue(:final text) || DateTimeValue(:final text) => parseDay(text),
  _ => null,
};

int? _time(PropertyValue? v) => switch (v) {
  // `startTime: 0930` is read by YAML as a number; Full Calendar writes `09:30`.
  NumberValue(:final value) when value >= 0 && value < 2400 && value % 100 < 60 =>
    value.round() ~/ 100 * 60 + value.round() % 100,
  _ => _text(v) == null ? null : parseTime(_text(v)!),
};

/// The title a note without one has: its name without its day or `(Every …)`.
String _titleOf(String name) => name.replaceFirst(RegExp(r'^(\d{4}-\d{2}-\d{2}|\([^)]*\))\s+'), '').trim();

/// The path of the series a `series: "[[…]]"` names, from the note at [path].
String? _seriesPath(String? link, String path) {
  if (link == null) return null;
  var target = link.trim();
  if (target.startsWith('[[') && target.endsWith(']]')) target = target.substring(2, target.length - 2);
  target = target.split('|').first.split('#').first.trim();
  if (target.isEmpty) return null;
  if (!target.endsWith('.md')) target = '$target.md';
  if (target.contains('/')) return target;
  final slash = path.lastIndexOf('/');
  return slash < 0 ? target : '${path.substring(0, slash + 1)}$target';
}

import 'days.dart';
import 'event.dart';
import 'repeat.dart';

// The calendars: the folders in `Events/`, their notes the events (FILE_FORMATS.md "Events").

/// The folder the calendars are in.
const eventsFolder = 'Events';

/// A calendar: a folder in [eventsFolder] (or that folder itself, "Events").
final class EventCalendar {
  const EventCalendar({required this.id, this.color});

  /// Its folder's path in the vault (`Events/Work`, `Events`).
  final String id;

  /// Its folder look's colour (a named colour or `#RRGGBB`); null: blue.
  final String? color;

  /// Its name: the folder's.
  String get name => id.split('/').last;

  @override
  bool operator ==(Object other) => other is EventCalendar && other.id == id && other.color == color;

  @override
  int get hashCode => Object.hash(id, color);
}

/// The calendar a note at [path] is an event of: its folder when that is [eventsFolder] or a
/// folder right in it; null for any other note (deeper folders' notes are only notes).
String? calendarOf(String path) {
  if (!path.endsWith('.md') || !path.startsWith('$eventsFolder/')) return null;
  final parts = path.split('/');
  return switch (parts.length) {
    2 => eventsFolder,
    3 when !parts[1].startsWith('.') => '$eventsFolder/${parts[1]}',
    _ => null,
  };
}

/// The calendar folder for a new calendar named [name].
String calendarFolder(String name) => '$eventsFolder/${_fileSafe(name)}';

/// The name Full Calendar gives [e]'s note (without `.md`): `2026-11-28 Dentist`,
/// `(Every M,W) Gym`, `(Every 2 weeks on Tuesday) Standup`.
String eventNoteName(CalEvent e) {
  final head = switch (e.noteType) {
    'single' => isoDay(e.start),
    'recurring' => '(Every ${lettersOf(e.weekdays).join(',')})',
    _ => '(${e.repeat == Repeat.custom && e.rule != null ? ruleWords(e.rule!) : e.repeatLabel})',
  };
  return _capped(_fileSafe('$head ${e.title}'));
}

final _nameHead = RegExp(r'^(?:\d{4}-\d{2}-\d{2}|\([^()]*\))\s+(?=\S)');

/// The event's own name out of its note's ([eventNoteName]: `Mum's birthday` of `(Every year on
/// 5 December) Mum's birthday`), for a list of files; null for a note that is no event ([calendarOf]).
String? eventNameOf(String path) => calendarOf(path) == null
    ? null
    : path.substring(path.lastIndexOf('/') + 1, path.length - 3).replaceFirst(_nameHead, '');

/// Names longer than this are cut (a file name's limit is 255 UTF-8 bytes).
const maxNoteName = 120;

String _capped(String name) {
  if (name.length <= maxNoteName) return name;
  var end = maxNoteName;
  final unit = name.codeUnitAt(end - 1);
  if (unit >= 0xD800 && unit <= 0xDBFF) end--; // not half an emoji
  return name.substring(0, end).trimRight();
}

/// [e]'s note's path: in its calendar's folder, its name with ` 2`, ` 3`… when [taken] has it
/// (paths, compared without case as the file systems do).
String eventPath(CalEvent e, Set<String> taken) =>
    freeNotePath('${e.calendar}/${eventNoteName(e)}', taken, self: e.id);

/// `[base].md`, or `[base] 2.md`, `[base] 3.md`… when [taken] has it (compared without case);
/// [self], the note's own path, counts as free.
String freeNotePath(String base, Set<String> taken, {String self = ''}) {
  final lower = {for (final t in taken) t.toLowerCase()};
  var path = '$base.md';
  for (var n = 2; lower.contains(path.toLowerCase()) && path.toLowerCase() != self.toLowerCase(); n++) {
    path = '$base $n.md';
  }
  return path;
}

/// A rule of its own in a few words for its note's name: "Every month", "Every 3 weeks".
String ruleWords(String rule) {
  final parts = ruleParts(rule) ?? const {};
  final unit = switch (parts['FREQ']) {
    'DAILY' => 'day',
    'WEEKLY' => 'week',
    'MONTHLY' => 'month',
    'YEARLY' => 'year',
    'HOURLY' => 'hour',
    _ => 'time',
  };
  final n = int.tryParse(parts['INTERVAL'] ?? '1') ?? 1;
  return n > 1 ? 'Every $n ${unit}s' : 'Every $unit';
}

/// [s] without the characters a file name or a link can't hold (`\ / : * ? " < > | # ^ [ ]`).
String _fileSafe(String s) => s.replaceAll(RegExp(r'[\\/:*?"<>|#^\[\]\r\n\t]'), '').trim();

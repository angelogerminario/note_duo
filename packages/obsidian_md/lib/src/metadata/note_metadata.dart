import '../inline/inline_node.dart';
import '../source_range.dart';

/// A calendar day without a time zone: daily notes, due dates and date properties never
/// shift when the device's zone changes.
final class LocalDate implements Comparable<LocalDate> {
  const LocalDate(this.year, this.month, this.day);

  final int year, month, day;

  static final _iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  /// Parses `YYYY-MM-DD`; null for anything else (month 1–12, day 1–31).
  static LocalDate? tryParse(String s) {
    final m = _iso.firstMatch(s);
    if (m == null) return null;
    final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
    if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    return LocalDate(y, mo, d);
  }

  /// The day [days] later (earlier when negative), across months and years. Counted in UTC,
  /// where every day is 24 hours.
  LocalDate addDays(int days) {
    final d = DateTime.utc(year, month, day + days);
    return LocalDate(d.year, d.month, d.day);
  }

  String get iso =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

  @override
  int compareTo(LocalDate other) => year != other.year
      ? year - other.year
      : month != other.month
      ? month - other.month
      : day - other.day;

  @override
  bool operator ==(Object other) =>
      other is LocalDate && other.year == year && other.month == month && other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => iso;
}

/// A typed frontmatter value: Obsidian's property types.
sealed class PropertyValue {
  const PropertyValue();
}

final class TextValue extends PropertyValue {
  const TextValue(this.text);
  final String text;
  @override
  bool operator ==(Object other) => other is TextValue && other.text == text;
  @override
  int get hashCode => text.hashCode;
  @override
  String toString() => 'text($text)';
}

final class ListValue extends PropertyValue {
  const ListValue(this.items);
  final List<String> items;
  @override
  bool operator ==(Object other) =>
      other is ListValue &&
      other.items.length == items.length &&
      Iterable<int>.generate(items.length).every((i) => other.items[i] == items[i]);
  @override
  int get hashCode => Object.hashAll(items);
  @override
  String toString() => 'list($items)';
}

final class NumberValue extends PropertyValue {
  const NumberValue(this.value);
  final double value;
  @override
  bool operator ==(Object other) => other is NumberValue && other.value == value;
  @override
  int get hashCode => value.hashCode;
  @override
  String toString() => 'number($value)';
}

final class CheckboxValue extends PropertyValue {
  const CheckboxValue(this.value);
  final bool value;
  @override
  bool operator ==(Object other) => other is CheckboxValue && other.value == value;
  @override
  int get hashCode => value.hashCode;
  @override
  String toString() => 'checkbox($value)';
}

final class DateValue extends PropertyValue {
  const DateValue(this.date);
  final LocalDate date;
  @override
  bool operator ==(Object other) => other is DateValue && other.date == date;
  @override
  int get hashCode => date.hashCode;
  @override
  String toString() => 'date($date)';
}

/// Date and time, kept as written (`2026-11-08T14:30`).
final class DateTimeValue extends PropertyValue {
  const DateTimeValue(this.text);
  final String text;
  @override
  bool operator ==(Object other) => other is DateTimeValue && other.text == text;
  @override
  int get hashCode => text.hashCode;
  @override
  String toString() => 'dateTime($text)';
}

final class NullValue extends PropertyValue {
  const NullValue();
  @override
  bool operator ==(Object other) => other is NullValue;
  @override
  int get hashCode => 0;
  @override
  String toString() => 'null';
}

final class Property {
  const Property(this.key, this.value, this.range);
  final String key;
  final PropertyValue value;

  /// The whole `key: value` entry (maybe several lines) in the note, for edits.
  final SourceRange range;
}

final class HeadingInfo {
  const HeadingInfo(this.level, this.text, this.range);
  final int level;

  /// Plain text (syntax removed).
  final String text;

  /// The heading line without its line ending.
  final SourceRange range;
}

enum LinkKind {
  wikiLink,
  embed,

  /// A Markdown link or image to a relative vault path (not web or mail links).
  markdown,
}

final class LinkInfo {
  const LinkInfo(this.kind, this.target, this.range, this.targetRange);
  final LinkKind kind;

  /// For Markdown links: the path percent-decoded, `.md` dropped, the fragment as heading.
  final WikiTarget target;

  /// The whole link syntax.
  final SourceRange range;

  /// Just the target as written: what a rename replaces.
  final SourceRange targetRange;

  @override
  bool operator ==(Object other) =>
      other is LinkInfo &&
      other.kind == kind &&
      other.target == target &&
      other.range == range &&
      other.targetRange == targetRange;

  @override
  int get hashCode => Object.hash(kind, target, range, targetRange);
}

/// Obsidian Tasks priority markers.
enum TaskPriority {
  lowest, // ⏬
  low, // 🔽
  normal, // none
  medium, // 🔼
  high, // ⏫
  highest, // 🔺
}

/// Task checkbox states as Obsidian (and its themes) write them.
enum TaskStatus {
  todo, // [ ]
  done, // [x] [X]
  inProgress, // [/]
  cancelled, // [-]
  deferred, // [>]
  question, // [?]
  other; // anything else

  static TaskStatus of(String char) => switch (char) {
    ' ' => todo,
    'x' || 'X' => done,
    '/' => inProgress,
    '-' => cancelled,
    '>' => deferred,
    '?' => question,
    _ => other,
  };

  /// Still to do (shown in the Tasks tab by default).
  bool get isOpen => this != done && this != cancelled;
}

final class TaskInfo {
  const TaskInfo({
    required this.state,
    required this.text,
    required this.line,
    required this.checkboxRange,
    required this.range,
    this.due,
    this.scheduled,
    this.start,
    this.completed,
    this.priority = TaskPriority.normal,
    this.tags = const [],
    this.headingPath = const [],
    this.depth = 0,
  });

  /// The character between the brackets.
  final String state;
  TaskStatus get status => TaskStatus.of(state);

  /// Text with the Tasks fields (dates, priority, recurrence) taken out, for display.
  final String text;

  /// Zero-based line number.
  final int line;

  /// The character between `[` and `]`: what toggling replaces.
  final SourceRange checkboxRange;

  /// The task's line without its line ending.
  final SourceRange range;
  final LocalDate? due, scheduled, start, completed;
  final TaskPriority priority;

  /// Tags on the task line, without `#`.
  final List<String> tags;

  /// Headings the task sits under, outermost first.
  final List<String> headingPath;

  /// Nesting under other list items (0 = top level).
  final int depth;
}

/// Everything the index needs to know about one note.
final class NoteMetadata {
  const NoteMetadata({
    this.title,
    this.properties = const [],
    this.tags = const [],
    this.aliases = const [],
    this.headings = const [],
    this.links = const [],
    this.tasks = const [],
    this.blockIds = const [],
    this.plainText = '',
    this.wordCount = 0,
  });

  /// The first H1, else null (callers fall back to the file name).
  final String? title;
  final List<Property> properties;

  /// Frontmatter `tags:` then inline tags, without `#`, deduplicated ignoring case, in order.
  final List<String> tags;

  /// Frontmatter `aliases:`.
  final List<String> aliases;
  final List<HeadingInfo> headings;
  final List<LinkInfo> links;
  final List<TaskInfo> tasks;

  /// `^block-id`s defined in the note.
  final List<String> blockIds;

  /// Text without syntax, one line per block, for search and previews.
  final String plainText;
  final int wordCount;

  /// The value of [key], ignoring case.
  PropertyValue? property(String key) {
    final k = key.toLowerCase();
    for (final p in properties) {
      if (p.key.toLowerCase() == k) return p.value;
    }
    return null;
  }
}

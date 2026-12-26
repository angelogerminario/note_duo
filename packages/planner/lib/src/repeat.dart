import 'package:rrule/rrule.dart';

import 'days.dart';
import 'rule_times.dart';

/// How an event repeats: the editor's choices, and [custom] for any other rule a note holds
/// (several weekdays, a COUNT, the second Tuesday…), kept as written.
enum Repeat {
  never,
  daily,
  weekdays,
  weekly,
  biweekly,
  monthly,
  yearly,
  custom;

  /// Its words for an event starting on [start]: "Every week on Tuesday".
  String label(DateTime start) => switch (this) {
    never => 'Never',
    daily => 'Every day',
    weekdays => 'Every weekday',
    weekly => 'Every week on ${weekdayNames[start.weekday - 1]}',
    biweekly => 'Every 2 weeks on ${weekdayNames[start.weekday - 1]}',
    monthly => 'Every month on the ${ordinal(start.day)}',
    yearly => 'Every year on ${start.day} ${monthNames[start.month - 1]}',
    custom => 'Custom',
  };

  /// What the editor offers.
  static const choices = [never, daily, weekdays, weekly, biweekly, monthly, yearly];
}

// Full Calendar's weekday letters (`daysOfWeek`), Sunday first, and RFC 5545's (`BYDAY`).
const _letters = 'UMTWRFS';
const _codes = ['SU', 'MO', 'TU', 'WE', 'TH', 'FR', 'SA'];

/// A weekday's letter in `daysOfWeek` (Dart's weekday: 1 Monday … 7 Sunday).
String weekdayLetter(int weekday) => _letters[weekday % 7];

/// The weekday of a `daysOfWeek` letter, or null.
int? weekdayOfLetter(String letter) {
  final i = _letters.indexOf(letter.trim().toUpperCase());
  return i < 0 || letter.trim().length != 1 ? null : (i == 0 ? 7 : i);
}

/// A weekday's `BYDAY` code.
String weekdayCode(int weekday) => _codes[weekday % 7];

/// [days]' letters, Monday first: `[M, W, F]`.
List<String> lettersOf(Set<int> days) => [
  for (var d = 1; d <= 7; d++)
    if (days.contains(d)) weekdayLetter(d),
];

const allDays = {1, 2, 3, 4, 5, 6, 7};
const workDays = {1, 2, 3, 4, 5};

/// What a rule read from a note comes to: one of the editor's repeats (`until` its last day),
/// several weekdays every week (`days`), or a `rule` of its own.
typedef RuleRead = ({Repeat repeat, DateTime? until, Set<int> days, String? rule});

/// The parts of an RRULE (`FREQ=WEEKLY;BYDAY=TU`; an `RRULE:` prefix and `DTSTART` lines are
/// left out), keys upper case; null when it has no FREQ.
Map<String, String>? ruleParts(String text) {
  final line = text
      .split(RegExp(r'[\r\n]+'))
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty && !l.toUpperCase().startsWith('DTSTART'))
      .join(';');
  final body = line.toUpperCase().startsWith('RRULE:') ? line.substring(6) : line;
  final parts = <String, String>{};
  for (final p in body.split(';')) {
    final eq = p.indexOf('=');
    if (eq > 0) parts[p.substring(0, eq).trim().toUpperCase()] = p.substring(eq + 1).trim().toUpperCase();
  }
  return parts.containsKey('FREQ') ? parts : null;
}

/// The day of an RRULE's UNTIL (`20270630`, `20270630T235959Z`), or null.
DateTime? untilDay(String value) {
  final m = RegExp(r'^(\d{4})(\d{2})(\d{2})').firstMatch(value);
  return m == null ? null : DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

/// [text], an RRULE for an event starting on [start], as the editor's repeats when it is one
/// of them, else kept as its `rule`; null when it can't be read.
RuleRead? readRule(String text, DateTime start) {
  final parts = ruleParts(text);
  if (parts == null || RuleDays.parse(text) == null) return null;
  final freq = parts['FREQ'], interval = int.tryParse(parts['INTERVAL'] ?? '1') ?? 1;
  final until = parts['UNTIL'] == null ? null : untilDay(parts['UNTIL']!);
  final known = parts.keys.toSet()..removeAll(const {'FREQ', 'INTERVAL', 'UNTIL', 'WKST'});
  final byDay = parts['BYDAY']?.split(',').map((c) => _codes.indexOf(c.trim())).toList();
  final days = byDay == null || byDay.contains(-1) ? null : {for (final i in byDay) i == 0 ? 7 : i};
  RuleRead as(Repeat r, [Set<int> d = const {}]) => (repeat: r, until: until, days: d, rule: null);
  RuleRead own() => (repeat: Repeat.custom, until: null, days: const {}, rule: _clean(text));
  final dayOnlyBy = known.isEmpty || (known.length == 1 && known.contains('BYDAY') && days != null);
  switch (freq) {
    case 'DAILY' when interval == 1 && known.isEmpty:
      return as(Repeat.daily);
    case 'WEEKLY' when dayOnlyBy && interval <= 2:
      final on = days ?? {start.weekday};
      if (on.length == 1 && on.first == start.weekday) {
        return as(interval == 1 ? Repeat.weekly : Repeat.biweekly);
      }
      if (interval == 1 && on.length == 5 && on.containsAll(workDays)) return as(Repeat.weekdays);
      if (interval == 1 && on.length == 7) return as(Repeat.daily);
      if (interval == 1 && on.contains(start.weekday)) return as(Repeat.custom, on);
      return own();
    case 'MONTHLY' when interval == 1 && _onlyDay(known, parts, start):
      return as(Repeat.monthly);
    case 'YEARLY' when interval == 1 && _onlyDate(known, parts, start):
      return as(Repeat.yearly);
  }
  return own();
}

bool _onlyDay(Set<String> known, Map<String, String> parts, DateTime start) =>
    known.isEmpty || (known.length == 1 && parts['BYMONTHDAY'] == '${start.day}');

bool _onlyDate(Set<String> known, Map<String, String> parts, DateTime start) =>
    known.isEmpty ||
    (known.length == 2 && parts['BYMONTH'] == '${start.month}' && parts['BYMONTHDAY'] == '${start.day}');

/// The rule as one line without `RRULE:` or `DTSTART`.
String _clean(String text) => text
    .split(RegExp(r'[\r\n]+'))
    .map((l) => l.trim())
    .where((l) => l.isNotEmpty && !l.toUpperCase().startsWith('DTSTART'))
    .map((l) => l.toUpperCase().startsWith('RRULE:') ? l.substring(6) : l)
    .join(';');

/// The RRULE written for [repeat] from [start] (`rrule`'s value), [until] its last day.
String ruleFor(Repeat repeat, DateTime start, {DateTime? until, Set<int> days = const {}, String? rule}) {
  final base = switch (repeat) {
    Repeat.daily => 'FREQ=DAILY',
    Repeat.weekdays => 'FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR',
    Repeat.weekly => 'FREQ=WEEKLY;BYDAY=${weekdayCode(start.weekday)}',
    Repeat.biweekly => 'FREQ=WEEKLY;INTERVAL=2;BYDAY=${weekdayCode(start.weekday)}',
    Repeat.monthly => 'FREQ=MONTHLY;BYMONTHDAY=${start.day}',
    Repeat.yearly => 'FREQ=YEARLY;BYMONTH=${start.month};BYMONTHDAY=${start.day}',
    Repeat.custom when rule != null => rule,
    Repeat.custom =>
      'FREQ=WEEKLY;BYDAY=${[for (var d = 1; d <= 7; d++)
        if (days.contains(d)) weekdayCode(d)].join(',')}',
    Repeat.never => throw ArgumentError('no rule for an event that does not repeat'),
  };
  if (repeat == Repeat.custom && rule != null) return base;
  return until == null ? base : '$base;UNTIL=${until.year}${two(until.month)}${two(until.day)}';
}

/// The days a rule of its own falls on, from its first start: computed as far as they are asked
/// for ([ruleDays]), then kept.
final class RuleDays {
  RuleDays._(this._rule);

  final RecurrenceRule _rule;
  Iterator<DateTime>? _next;
  final _days = <int>[];
  bool _done = false;

  /// The rule [text], or null when it can't be read.
  static RuleDays? parse(String text) {
    final rule = readRecurrence(_clean(text));
    return rule == null ? null : RuleDays._(rule);
  }

  static int _number(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

  /// Whether a time from [first] falls on [day].
  bool contains(DateTime first, DateTime day) {
    final want = _number(day);
    _next ??= ruleDays(
      _rule,
      DateTime.utc(first.year, first.month, first.day, first.hour, first.minute),
    ).iterator;
    while (!_done && (_days.isEmpty || _days.last < want)) {
      if (_days.length > 20000 || !_moveNext()) {
        _done = true;
      } else {
        final d = _number(_next!.current);
        if (_days.isEmpty || _days.last < d) _days.add(d);
      }
    }
    var lo = 0, hi = _days.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (_days[mid] == want) return true;
      _days[mid] < want ? lo = mid + 1 : hi = mid - 1;
    }
    return false;
  }

  /// False at the end, and for a step past any date (`INTERVAL=99999999999`).
  bool _moveNext() {
    try {
      return _next!.moveNext();
    } on Object {
      return false;
    }
  }
}

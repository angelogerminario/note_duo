import 'dart:math' as math;

import 'days.dart';
import 'repeat.dart';
import 'urgency.dart';

/// An event, or a repeating one's series: one note in a calendar's folder (FILE_FORMATS.md
/// "Events"). What changes on a series changes every day it falls on; a day changed on its own
/// is an event of its own naming its [series], and the series skips that day.
final class CalEvent {
  CalEvent({
    required this.id,
    required this.calendar,
    required this.title,
    required this.start,
    required this.end,
    this.allDay = false,
    this.repeat = Repeat.never,
    this.days = const {},
    this.rule,
    this.until,
    this.skipped = const {},
    this.series,
    this.color,
    this.location,
    this.link,
    this.notes,
    this.reminder,
    this.urgency,
    this.type,
  });

  /// Its note's path in the vault (`Events/Work/2026-11-28 Dentist.md`); a new one's: empty.
  final String id;

  /// Its calendar's id: the folder's path (`Events/Work`, `Events`).
  final String calendar;
  final String title;

  /// Its first start and end; an all-day one's first and last day (at midnight).
  final DateTime start, end;
  final bool allDay;
  final Repeat repeat;

  /// A [Repeat.custom] one's weekdays every week (1 Monday … 7 Sunday), when [rule] is null.
  final Set<int> days;

  /// A [Repeat.custom] one's own RRULE (`FREQ=MONTHLY;BYDAY=2TU`), kept as its note has it.
  final String? rule;

  /// The last day it repeats on (a [rule]'s own UNTIL stays in the rule).
  final DateTime? until;

  /// The days left out of the series (deleted, or changed on their own).
  final Set<DateTime> skipped;

  /// The note of the series a day changed on its own came from: it takes that series' colour.
  final String? series;

  /// Its own colour (a named colour or `#RRGGBB`); null: its series', else its calendar's.
  final String? color;
  final String? location;

  /// A video call's or an invitation's link.
  final String? link;
  final String? notes;

  /// Minutes before its start; null: no reminder. All day: whole days before ([daysBefore]), null
  /// on the day itself.
  final int? reminder;

  /// How its notification comes; null: as its calendar's do.
  final Urgency? urgency;

  /// How many days before an all-day event's first [reminder] is (an account's "15 hours
  /// before", nine in the morning of the day before, is one).
  int get daysBefore => ((reminder ?? 0) / Duration.minutesPerDay).round();

  /// The `type` its note was read with (`single`, `recurring`, `rrule`); null: a new one. A
  /// note read as `rrule` stays one ([noteType]).
  final String? type;

  /// The `type` its note is written with: `recurring` for every day, weekday, week and a week's
  /// days, `rrule` for the others and for any series with a day left out (internal 898).
  String get noteType => switch (repeat) {
    Repeat.never => 'single',
    Repeat.daily || Repeat.weekdays || Repeat.weekly when skipped.isEmpty && type != 'rrule' => 'recurring',
    Repeat.custom when rule == null && skipped.isEmpty && type != 'rrule' => 'recurring',
    _ => 'rrule',
  };

  /// The series with [day] left out (deleted on its own).
  CalEvent skipping(DateTime day) => copyWith(skipped: {...skipped, dayOnly(day)});

  /// [day]'s time as an event of its own (changed on its own: "this time only"), naming this
  /// series; the series then skips the day ([skipping]).
  CalEvent detached(DateTime day) {
    final o = copyWith(skipped: {...skipped}..remove(dayOnly(day))).on(day);
    return CalEvent(
      id: '',
      calendar: calendar,
      title: title,
      start: o?.start ?? start,
      end: o?.end ?? end,
      allDay: allDay,
      series: id,
      color: color,
      location: location,
      link: link,
      notes: notes,
      reminder: reminder,
      urgency: urgency,
    );
  }

  /// The weekdays it falls on in a week it repeats (a `recurring` note's `daysOfWeek`).
  Set<int> get weekdays => switch (repeat) {
    Repeat.daily => allDays,
    Repeat.weekdays => workDays,
    Repeat.custom => days,
    _ => {start.weekday},
  };

  bool get repeats => repeat != Repeat.never;
  Duration get length => end.difference(start);

  late final RuleDays? _ruleDays = rule == null ? null : RuleDays.parse(rule!);

  /// Its repeat in words: "Every week on Tuesday", "Every Mon, Wed", "Custom".
  String get repeatLabel => switch (repeat) {
    Repeat.custom when rule == null && days.isNotEmpty =>
      'Every ${[for (var d = 1; d <= 7; d++)
        if (days.contains(d)) weekdayShort[d - 1]].join(', ')}',
    _ => repeat.label(start),
  };

  /// The meeting service its [link] is on, for its Join button.
  String? get meeting {
    final l = link?.toLowerCase();
    if (l == null || l.isEmpty) return null;
    if (l.contains('meet.google')) return 'Google Meet';
    if (l.contains('zoom.')) return 'Zoom';
    if (l.contains('teams.')) return 'Microsoft Teams';
    if (l.contains('facetime')) return 'FaceTime';
    return null;
  }

  static const _keep = Object();

  CalEvent copyWith({
    String? id,
    String? calendar,
    String? title,
    DateTime? start,
    DateTime? end,
    bool? allDay,
    Repeat? repeat,
    Set<int>? days,
    Object? rule = _keep,
    Object? until = _keep,
    Set<DateTime>? skipped,
    Object? series = _keep,
    Object? color = _keep,
    Object? location = _keep,
    Object? link = _keep,
    Object? notes = _keep,
    Object? reminder = _keep,
    Object? urgency = _keep,
    Object? type = _keep,
  }) => CalEvent(
    id: id ?? this.id,
    calendar: calendar ?? this.calendar,
    title: title ?? this.title,
    start: start ?? this.start,
    end: end ?? this.end,
    allDay: allDay ?? this.allDay,
    repeat: repeat ?? this.repeat,
    days: days ?? this.days,
    rule: rule == _keep ? this.rule : rule as String?,
    until: until == _keep ? this.until : until as DateTime?,
    skipped: skipped ?? this.skipped,
    series: series == _keep ? this.series : series as String?,
    color: color == _keep ? this.color : color as String?,
    location: location == _keep ? this.location : location as String?,
    link: link == _keep ? this.link : link as String?,
    notes: notes == _keep ? this.notes : notes as String?,
    reminder: reminder == _keep ? this.reminder : reminder as int?,
    urgency: urgency == _keep ? this.urgency : urgency as Urgency?,
    type: type == _keep ? this.type : type as String?,
  );

  /// Whether a time of the series starts on [day].
  bool startsOn(DateTime day) {
    final first = dayOnly(start), d = dayOnly(day);
    if (d.isBefore(first)) return false;
    if (until case final u? when d.isAfter(dayOnly(u))) return false;
    if (skipped.contains(d)) return false;
    final gap = daysBetween(first, d);
    return switch (repeat) {
      Repeat.never => gap == 0,
      Repeat.daily => true,
      Repeat.weekdays => d.weekday <= 5,
      Repeat.weekly => gap % 7 == 0,
      Repeat.biweekly => gap % 14 == 0,
      Repeat.monthly => d.day == first.day,
      Repeat.yearly => d.day == first.day && d.month == first.month,
      Repeat.custom when rule != null => _ruleDays?.contains(start, d) ?? gap == 0,
      Repeat.custom => days.contains(d.weekday),
    };
  }

  /// Its time that touches [day] (one, or none; a long one that began days before counts).
  Occurrence? on(DateTime day) {
    final d = dayOnly(day);
    // How many days before [day] a time touching it can have started.
    final back = allDay
        ? daysBetween(start, end)
        : daysBetween(start, end.subtract(const Duration(minutes: 1)));
    // One that never repeats started when it did: an event may say it lasts thousands of years.
    final least = repeats ? 0 : math.max(0, daysBetween(start, d));
    final most = repeats ? math.min(back, 3700) : math.min(back, least);
    for (var i = least; i <= most; i++) {
      final from = addDays(d, -i);
      if (!startsOn(from)) continue;
      final s = allDay ? from : DateTime(from.year, from.month, from.day, start.hour, start.minute);
      final o = Occurrence(this, s, allDay ? addDays(s, daysBetween(start, end)) : s.add(length));
      if (o.touches(d)) return o;
    }
    return null;
  }

  /// Its times touching the days from [from] to [to] (both included), each once.
  List<Occurrence> between(DateTime from, DateTime to) {
    final seen = <String>{};
    return [
      for (var d = dayOnly(from); !d.isAfter(to); d = addDays(d, 1))
        if (on(d) case final o? when seen.add(o.key)) o,
    ];
  }
}

/// One time of an event: its own start and end (a series' day).
final class Occurrence {
  const Occurrence(this.event, this.start, this.end);

  final CalEvent event;

  /// Its start and end; all day: its first and last day.
  final DateTime start, end;

  /// The event at this time (what an editor of this time alone starts from).
  CalEvent get alone => event.copyWith(start: start, end: end);

  /// The day it starts: with the event's id, it names this time.
  DateTime get day => dayOnly(start);
  String get key => '${event.id}@${isoDay(day)}';

  /// Whether any of it is on [day] (all day: its days, [end] the last).
  bool touches(DateTime day) {
    final from = dayOnly(day), to = addDays(from, 1);
    if (event.allDay) return !from.isBefore(dayOnly(start)) && !from.isAfter(dayOnly(end));
    return start.isBefore(to) && end.isAfter(from) || (start == end && sameDay(start, from));
  }

  bool get overDays =>
      event.allDay ? !sameDay(start, end) : !sameDay(start, end.subtract(const Duration(minutes: 1)));

  @override
  bool operator ==(Object other) => other is Occurrence && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// [events]' times on [day], all-day ones first, then by start.
List<Occurrence> occurrencesOn(Iterable<CalEvent> events, DateTime day) =>
    [for (final e in events) ?e.on(day)]..sort(byStart);

int byStart(Occurrence a, Occurrence b) => a.event.allDay != b.event.allDay
    ? (a.event.allDay ? -1 : 1)
    : a.start.compareTo(b.start) != 0
    ? a.start.compareTo(b.start)
    : a.event.title.compareTo(b.event.title);

/// [event]'s colour: its own, its series', else its calendar's ([calendars]: id → colour),
/// else blue.
String colorOf(CalEvent event, Map<String, CalEvent> byId, Map<String, String?> calendars) =>
    event.color ??
    (event.series == null ? null : byId[event.series]?.color) ??
    calendars[event.calendar] ??
    'blue';

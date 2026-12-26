import 'package:obsidian_md/obsidian_md.dart' show LocalDate, TaskPriority, TaskReminder;

import 'alert_words.dart';
import 'days.dart';
import 'event.dart';
import 'todo_file.dart';
import 'urgency.dart';

// What notifies, and when (internal 1289): the events' reminders, the to-dos', and a quiet
// summary every morning, worked out ahead for the system to show with the app closed.

/// A calendar whose events notify.
final class AlertCalendar {
  const AlertCalendar(this.events, {this.level, this.usual, this.keepsReminders = true});

  final Iterable<CalEvent> events;

  /// How its events notify as picked on this device; null: as [usual].
  final Urgency? level;

  /// How they do until a [level] is picked; null: urgent with a time, normal all day.
  final Urgency? usual;

  /// Whether its events can have a reminder of their own (a subscription's can't: once it
  /// notifies, [AlertOptions.reminder] is theirs).
  final bool keepsReminders;

  Urgency urgencyOf(CalEvent e) =>
      e.urgency ?? level ?? usual ?? (e.allDay ? Urgency.normal : Urgency.urgent);

  int? reminderOf(CalEvent e, AlertOptions options) =>
      e.reminder ?? (!keepsReminders && urgencyOf(e) > Urgency.quiet ? options.reminder : null);
}

/// A list of to-dos that notify: its name, how it does as picked on this device (null: quiet).
typedef AlertList = ({String title, Iterable<Todo> todos, Urgency? level});

/// A to-do's urgency: its flag's, or its list's when that is more; none from a list turned off.
Urgency urgencyOfTodo(Todo todo, [Urgency? list]) {
  if (list == Urgency.off) return Urgency.off;
  final flag = todo.urgent ? Urgency.urgent : (todo.flagged ? Urgency.normal : Urgency.quiet);
  return list != null && list > flag ? list : flag;
}

/// The device's choices.
final class AlertOptions {
  const AlertOptions({
    this.morning = 9 * 60,
    this.reminder = 10,
    this.summary = true,
    this.hideTitles = false,
    this.clock = hhmm,
  });

  /// When the day's own come (all-day events, to-dos with no time, the summary), in minutes from
  /// midnight.
  final int morning;

  /// Minutes before its start for an event that can't have a reminder of its own; null: none.
  final int? reminder;

  /// Whether the morning's summary comes.
  final bool summary;

  /// Says no names (a vault behind Face ID).
  final bool hideTitles;

  /// A time in a notification's words (the device's 12 or 24 hours).
  final String Function(DateTime time) clock;
}

/// What a tap on a notification opens.
enum AlertKind { event, todo, day }

/// One notification to come.
final class PlannedAlert {
  const PlannedAlert({
    required this.kind,
    required this.id,
    required this.day,
    required this.at,
    required this.urgency,
    required this.title,
    required this.body,
  });

  final AlertKind kind;

  /// An event's id, a to-do's words, empty for a day's summary.
  final String id;

  /// The day it is about.
  final DateTime day;
  final DateTime at;
  final Urgency urgency;
  final String title, body;

  /// Names it: the same event's time or to-do has the same one each time it is planned.
  String get key => '${kind.name}:$id@${isoDay(day)}';

  @override
  bool operator ==(Object other) =>
      other is PlannedAlert &&
      other.key == key &&
      other.at == at &&
      other.urgency == urgency &&
      other.title == title &&
      other.body == body;

  @override
  int get hashCode => Object.hash(key, at, urgency, title, body);

  @override
  String toString() => '${isoDay(at)} ${hhmm(at)} ${urgency.name} "$title" "$body"';
}

/// How many days ahead notifications are planned.
const alertDays = 30;

/// The notifications after [now], the nearest first: at most [most] (iOS keeps 64 waiting per
/// app), none past [days] days ahead. Worked out again whenever something changes.
List<PlannedAlert> planAlerts({
  required DateTime now,
  Iterable<AlertCalendar> calendars = const [],
  Iterable<AlertList> lists = const [],
  AlertOptions options = const AlertOptions(),
  int most = 60,
  int days = alertDays,
}) {
  final plan = _Plan(now, options, days);
  calendars.forEach(plan.calendar);
  lists.forEach(plan.list);
  if (options.summary) plan.summaries();
  plan.out.sort((a, b) {
    final when = a.at.compareTo(b.at);
    return when != 0 ? when : b.urgency.index - a.urgency.index;
  });
  return plan.out.take(most).toList();
}

final class _Plan {
  _Plan(this.now, this.options, int days) : today = dayOnly(now), last = addDays(dayOnly(now), days);

  final DateTime now, today, last;
  final AlertOptions options;
  final out = <PlannedAlert>[];

  /// What each day's summary says.
  final _days = <DateTime, DaySummary>{};

  /// The open to-dos with a day, for the summaries: the day, and whether it notifies by itself
  /// that morning.
  final _due = <({DateTime day, bool alone})>[];

  DaySummary _on(DateTime day) => _days[dayOnly(day)] ??= DaySummary();

  DateTime _morning(DateTime day) => DateTime(day.year, day.month, day.day, 0, options.morning);

  void _add(PlannedAlert alert) {
    if (alert.at.isAfter(now) && alert.at.isBefore(addDays(last, 1))) out.add(alert);
  }

  void calendar(AlertCalendar calendar) {
    for (final e in calendar.events) {
      final urgency = calendar.urgencyOf(e);
      if (urgency == Urgency.off) continue;
      final reminder = calendar.reminderOf(e, options);
      final lead = e.allDay ? e.daysBefore : (reminder ?? 0) ~/ Duration.minutesPerDay + 1;
      for (final o in _times(e, addDays(last, lead))) {
        e.allDay ? _allDay(o, urgency) : _timed(o, urgency, reminder);
      }
    }
  }

  /// [e]'s times from today to [to].
  Iterable<Occurrence> _times(CalEvent e, DateTime to) {
    if (e.start.isAfter(addDays(to, 1))) return const [];
    if (e.repeats) return e.between(today, to);
    return [if (!e.end.isBefore(today)) Occurrence(e, e.start, e.end)];
  }

  void _timed(Occurrence o, Urgency urgency, int? reminder) {
    // One already begun by then isn't the morning's news.
    if (!o.start.isBefore(_morning(o.start))) _on(o.start).starts(o);
    if (reminder == null) return;
    final at = o.start.subtract(Duration(minutes: reminder));
    _add(_event(o, at, urgency, timedWords(o, at, hideTitles: options.hideTitles, clock: options.clock)));
  }

  /// A quiet one with no reminder is only in its first day's summary.
  void _allDay(Occurrence o, Urgency urgency) {
    if (urgency == Urgency.quiet && o.event.reminder == null) {
      _on(o.start).allDay.add(o.event.title);
      return;
    }
    final before = o.event.daysBefore, at = _morning(addDays(o.start, -before));
    _add(_event(o, at, urgency, allDayWords(o, before, hideTitles: options.hideTitles)));
  }

  PlannedAlert _event(Occurrence o, DateTime at, Urgency urgency, String body) => PlannedAlert(
    kind: AlertKind.event,
    id: o.event.id,
    day: o.day,
    at: at,
    urgency: urgency,
    title: options.hideTitles ? 'Event' : o.event.title,
    body: body,
  );

  void list(AlertList list) {
    for (final t in list.todos) {
      final urgency = urgencyOfTodo(t, list.level);
      if (t.done || urgency == Urgency.off) continue;
      final due = t.due == null ? null : dateOf(t.due!);
      final reminder = t.reminder;
      final alone = reminder == null && urgency > Urgency.quiet;
      if (due != null) _due.add((day: due, alone: alone));
      final at = reminder != null
          ? DateTime(
              reminder.day.year,
              reminder.day.month,
              reminder.day.day,
              0,
              reminder.minutes ?? options.morning,
            )
          : alone && due != null
          ? _morning(due)
          : null;
      if (at == null) continue;
      _add(
        PlannedAlert(
          kind: AlertKind.todo,
          id: t.title,
          day: dayOnly(at),
          at: at,
          // A reminder asked for is heard, flag or not.
          urgency: urgency > Urgency.normal ? urgency : Urgency.normal,
          title: options.hideTitles ? 'To-do' : t.title,
          body: todoWords(due, at, options.hideTitles ? null : list.title),
        ),
      );
    }
  }

  void summaries() {
    for (var day = today; !day.isAfter(last); day = addDays(day, 1)) {
      final at = _morning(day);
      if (!at.isAfter(now)) continue;
      final said = _days[day] ?? DaySummary();
      for (final t in _due) {
        if (t.day.isBefore(day)) said.late++;
        if (t.day == day && !t.alone) said.todos++;
      }
      // Late to-dos alone are said for a week: the app not opened since, they'd say the same daily
      // (and take the room the system gives).
      if (said.onlyLate && daysBetween(today, day) > 7) continue;
      final body = said.words(hideTitles: options.hideTitles, clock: options.clock);
      if (body.isEmpty) continue;
      out.add(
        PlannedAlert(
          kind: AlertKind.day,
          id: '',
          day: day,
          at: at,
          urgency: Urgency.quiet,
          title: 'Today, ${shortDay(day)}',
          body: body,
        ),
      );
    }
  }
}

/// The reminder a to-do starts with when one is asked for: the [morning] of its day [due] when
/// that is still to come, else the next full hour.
TaskReminder firstReminder(DateTime now, {LocalDate? due, int morning = 9 * 60}) {
  if (due != null && DateTime(due.year, due.month, due.day, 0, morning).isAfter(now)) {
    return (day: due, minutes: morning);
  }
  final next = DateTime(now.year, now.month, now.day, now.hour + 1);
  return (day: localDateOf(next), minutes: next.hour * 60);
}

/// The flag a to-do's priority is: none, flagged or urgent.
enum TodoFlag {
  none('None', TaskPriority.normal),
  flagged('Flagged', TaskPriority.high),
  urgent('Urgent', TaskPriority.highest);

  const TodoFlag(this.label, this.priority);

  final String label;

  /// What it writes.
  final TaskPriority priority;

  static TodoFlag of(Todo todo) => todo.urgent ? urgent : (todo.flagged ? flagged : none);
}

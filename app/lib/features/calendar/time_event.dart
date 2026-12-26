import 'package:kalender/kalender.dart';

import 'package:planner/planner.dart';
import 'cal_model.dart';

/// An event's time or a task's day as kalender holds it: an all-day one ends at the midnight
/// after its last day; a task is all day on the day it shows (today, when late).
class TimeEvent extends KalenderEvent {
  TimeEvent._(
    this.occurrence,
    this.task, {
    required super.start,
    required super.end,
    super.isAllDay,
    super.id,
    super.interaction,
  });

  factory TimeEvent.of(Occurrence o, {required bool readOnly}) {
    final e = o.event;
    final interaction = EventInteraction.fromCanModify(!readOnly);
    return e.allDay
        ? TimeEvent._(
            o,
            null,
            id: o.key,
            start: dayOnly(o.start),
            end: addDays(dayOnly(o.end), 1),
            isAllDay: true,
            interaction: interaction,
          )
        : TimeEvent._(o, null, id: o.key, start: o.start, end: o.end, interaction: interaction);
  }

  factory TimeEvent.task(Task t, DateTime day) => TimeEvent._(
    null,
    t,
    id: 'task-${t.id}',
    start: day,
    end: addDays(day, 1),
    isAllDay: true,
    interaction: EventInteraction.allowNone(),
  );

  final Occurrence? occurrence;
  final Task? task;

  /// The event at [updated]'s times.
  CalEvent moved(KalenderEvent updated) {
    final source = occurrence!.alone;
    final start = updated.start.toLocal(), end = updated.end.toLocal();
    return source.allDay
        ? source.copyWith(start: dayOnly(start), end: dayOnly(end.subtract(const Duration(minutes: 1))))
        : source.copyWith(start: start, end: end);
  }

  @override
  TimeEvent copyWithData({required DateTime start, required DateTime end}) =>
      TimeEvent._(occurrence, task, start: start, end: end);

  @override
  bool operator ==(Object other) =>
      super == other && other is TimeEvent && other.occurrence == occurrence && identical(other.task, task);

  @override
  int get hashCode => Object.hash(super.hashCode, occurrence, task);
}

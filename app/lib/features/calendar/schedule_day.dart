import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import 'cal_model.dart';
import 'cal_state.dart';
import 'rows.dart';

/// A day of Schedule: its date in a column at the start (the weekday over the number, today's
/// number on the accent: the list's clearest mark); beside it, on top, its to-dos in a
/// box ([DayTodos]; today's start with those of the days gone), then its
/// events ("Nothing planned." when it has neither); on today a line where now is, before the
/// first event not over yet.
class ScheduleDay extends StatelessWidget {
  const ScheduleDay(this.day, {super.key, this.draggable = false});

  final DateTime day;
  final bool draggable;

  static const dateWidth = 48.0;

  @override
  Widget build(BuildContext context) {
    final state = CalScope.book(context), tokens = context.tokens;
    final events = state.on(day), tasks = state.tasksDue(day);
    final v = tokens.gap * 0.85, rows = EdgeInsets.fromLTRB(0, v, tokens.padding, v);
    var now = -1;
    if (sameDay(day, state.today) && events.any((o) => !o.event.allDay)) {
      now = events.indexWhere((o) => !o.event.allDay && o.end.isAfter(state.now));
      if (now < 0) now = events.length;
    }
    return Padding(
      padding: EdgeInsets.symmetric(vertical: tokens.gap * 0.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(tokens.padding, v * 0.5, tokens.gap, 0),
            child: SizedBox(width: dateWidth, child: ScheduleDate(day)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (tasks.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      0,
                      v * 0.75,
                      tokens.padding,
                      events.isEmpty ? v * 0.5 : tokens.gap,
                    ),
                    child: DayTodos(
                      tasks,
                      day: day,
                      key: Key('todo-${day.month}-${day.day}'),
                      draggable: draggable,
                    ),
                  ),
                for (final (i, o) in events.indexed) ...[
                  if (i == now) const NowLine(),
                  EventRow(o, key: ValueKey(o.key), day: day, padding: rows),
                ],
                if (now == events.length) const NowLine(),
                if (events.isEmpty && tasks.isEmpty)
                  Padding(
                    padding: EdgeInsets.fromLTRB(0, tokens.gap * 1.5, tokens.padding, v),
                    child: Text('Nothing planned', style: context.text.mutedSm),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A day's to-dos in one box, what there is to do apart from the places to be: a line each (what
/// it has besides under it), with its day only when that isn't [day].
class DayTodos extends StatelessWidget {
  const DayTodos(this.tasks, {super.key, required this.day, this.draggable = false});

  final List<Task> tasks;
  final DateTime day;
  final bool draggable;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme, tokens = context.tokens;
    final radius = theme.style.borderRadius.md;
    return Semantics(
      container: true,
      label: 'To-dos',
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border.all(color: theme.colors.border, width: theme.style.borderWidth),
          borderRadius: radius,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: ColoredBox(
            color: theme.colors.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, t) in tasks.indexed) ...[
                  if (i > 0) const Rule(),
                  TaskRow(
                    t,
                    key: ValueKey(t.id),
                    draggable: draggable,
                    look: TodoLook.boxed,
                    day: day,
                    padding: EdgeInsets.symmetric(horizontal: tokens.gap * 1.5, vertical: tokens.gap * 1.1),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A day's date in Schedule: its weekday over its number; today's number on the accent (forui's
/// medium corners), the weekday in the accent too.
class ScheduleDate extends StatelessWidget {
  const ScheduleDate(this.day, {super.key});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final state = CalScope.book(context), theme = context.theme, colors = theme.colors;
    final today = sameDay(day, state.today);
    return Column(
      key: Key(today ? 'schedule-today' : 'schedule-date-${day.month}-${day.day}'),
      spacing: 2,
      children: [
        Text(
          weekdayShort[day.weekday - 1],
          style: context.text.xs.medium.copyWith(color: today ? colors.primary : colors.mutedForeground),
        ),
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            color: today ? colors.primary : colors.primary.withValues(alpha: 0),
            shape: RoundedSuperellipseBorder(borderRadius: theme.style.borderRadius.md),
          ),
          child: Text(
            '${day.day}',
            style: context.text.lg.semiBold.copyWith(
              color: today ? colors.primaryForeground : colors.foreground,
              height: 1,
            ),
          ),
        ),
      ],
    );
  }
}

/// Now, among today's events: a red dot on a red hairline (the calendars' "now").
class NowLine extends StatelessWidget {
  const NowLine({super.key});

  @override
  Widget build(BuildContext context) {
    final red = context.tokens.named.red;
    return SizedBox(
      key: const Key('schedule-now'),
      height: 10,
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: red, shape: BoxShape.circle),
          ),
          Expanded(child: Container(height: 1.5, color: red)),
          SizedBox(width: context.tokens.padding),
        ],
      ),
    );
  }
}

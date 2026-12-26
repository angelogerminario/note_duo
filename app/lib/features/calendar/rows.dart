import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import 'cal_model.dart';
import 'cal_state.dart';
import 'event_detail.dart';

/// An event in a day's list: its times (or "all day"), a bar of its colour, its name, its
/// calendar and place; a repeat and a call's mark. A tap shows its details (beside it with
/// room, a sheet on a phone).
class EventRow extends StatelessWidget {
  const EventRow(this.o, {super.key, required this.day, this.padding});

  final Occurrence o;
  final DateTime day;

  /// Round its words (else the list's sides and a little above and below).
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final state = CalScope.book(context), tokens = context.tokens, colors = context.theme.colors;
    // The pressed shape reaches half into the room at its sides.
    final side = padding == null ? tokens.padding / 2 : 0.0;
    final e = o.event, color = state.colorOfEvent(e).on(context);
    final starts = sameDay(o.start, day), ends = sameDay(o.end, day) || e.allDay;
    final times = e.allDay
        ? const ['all day']
        : [starts ? context.clock(o.start) : '…', ends ? context.clock(o.end) : '…'];
    final calendar = state.calendarOf(e.calendar);
    final sub = [calendar.name, ?e.location].join(' · ');
    return DetailAnchor(
      o: o,
      on: day,
      child: FTappable(
        key: Key('event-${e.title}'),
        onPress: () => openDetail(context, o, on: day),
        builder: (context, variants, child) => RowPress(variants, side: side, child: child!),
        child: Padding(
          padding: padding ?? EdgeInsets.symmetric(horizontal: tokens.padding - side, vertical: tokens.gap * 0.85),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: tokens.gap * 1.25,
              children: [
                SizedBox(
                  width: timesWidth(context),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(times.first, style: context.text.xs.medium),
                      if (times.length > 1) Text(times.last, style: context.text.mutedXs),
                    ],
                  ),
                ),
                Container(
                  width: 4,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.all(context.tokens.capsule(4)),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.title, style: context.text.md.medium),
                      Text(sub, style: context.text.mutedXs, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
                if (e.repeats || e.series != null)
                  Icon(AppIcons.repeats, size: 13, color: colors.mutedForeground),
                if (e.meeting != null) Icon(AppIcons.meeting, size: 14, color: colors.mutedForeground),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// An event on one line, for a narrow list (the sidebar's): when it starts (`all day`), its
/// calendar's colour, its name; a tap shows its details.
class EventLine extends StatelessWidget {
  const EventLine(this.o, {super.key, required this.day});

  final Occurrence o;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    return DetailAnchor(
      o: o,
      on: day,
      child: EventLineRow(
        o,
        day: day,
        color: CalScope.book(context).colorOfEvent(o.event).on(context),
        onPress: () => openDetail(context, o, on: day),
      ),
    );
  }
}

/// A to-do in the calendar: the To-do screen's own row ([TodoRow], internal 1164) with its
/// list's colour; under a [day]'s heading it says its own only when it is another (late); a tap opens
/// the To-do editor, a hold (a right click) its menu; with room it drags onto a day of the calendar
/// ([draggable]).
class TaskRow extends ConsumerWidget {
  const TaskRow(
    this.task, {
    super.key,
    this.draggable = false,
    this.padding,
    this.look = TodoLook.full,
    this.day,
  });

  final Task task;

  /// Round its words (else the list's sides and a little above and below).
  final EdgeInsets? padding;
  final bool draggable;
  final TodoLook look;
  final DateTime? day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = CalScope.book(context), t = task;
    return TodoRow(
      t.todo,
      file: ref.watch(todoFileProvider) ?? TodoFile(''),
      showList: look == TodoLook.full,
      showDay: day == null || t.todo.due == null || !sameDay(dateOf(t.todo.due!), day!),
      look: look,
      listColor: state.calendarOf(t.list).color.on(context),
      padding: padding,
      drag: draggable ? (data: t, feedback: TaskDragPill(t)) : null,
    );
  }
}

/// What follows the finger while a task is dragged onto a day.
class TaskDragPill extends StatelessWidget {
  const TaskDragPill(this.task, {super.key});

  final Task task;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return Container(
      constraints: const BoxConstraints(maxWidth: 260),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.all(context.tokens.cornerAt(10)),
        border: Border.all(color: colors.border),
        boxShadow: context.tokens.windowShadow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          Icon(FLucideIcons.square, size: 14, color: colors.mutedForeground),
          Flexible(
            child: Text(
              task.title,
              style: context.text.sm.medium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

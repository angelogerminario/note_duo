import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import 'cal_model.dart';
import 'cal_state.dart';
import 'rows.dart';
import 'side_section.dart';

// The sidebar's "what is next": a line for each event and to-do, by day.

/// Today: a field for a to-do due today, its events, then its to-dos (the late ones first, their day
/// in red).
class TodaySection extends StatelessWidget {
  const TodaySection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = CalScope.book(context), tokens = context.tokens;
    final lines = _dayLines(state, state.today);
    return SideSection(
      id: 'today',
      title: 'Today',
      icon: FLucideIcons.sun,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(tokens.padding, 0, tokens.padding, tokens.gap * 0.5),
            child: QuickAdd(day: state.today, hint: 'Add a to-do for today'),
          ),
          ...lines,
          if (lines.isEmpty) const _Nothing('Nothing planned'),
        ],
      ),
    );
  }
}

/// The seven days after today that have something, each its events then its to-dos. Show All goes
/// on: [far] days of events, every to-do to come, those without a day, the done ones.
class NextDaysSection extends ConsumerStatefulWidget {
  const NextDaysSection({super.key});

  static const near = 7, far = 30;

  @override
  ConsumerState<NextDaysSection> createState() => _NextDaysSectionState();
}

class _NextDaysSectionState extends ConsumerState<NextDaysSection> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final state = CalScope.book(context), today = state.today;
    final last = addDays(today, _all ? NextDaysSection.far : NextDaysSection.near);
    final open = [
      for (final t in state.shownTasks)
        if (!t.todo.done) t,
    ];
    final days = {
      for (var d = addDays(today, 1); !d.isAfter(last); d = addDays(d, 1)) d,
      if (_all)
        for (final t in open)
          if (t.todo.due case final due? when dateOf(due).isAfter(last)) dateOf(due),
    }.toList()..sort();
    final parts = [
      for (final d in days)
        if (_dayLines(state, d) case final lines when lines.isNotEmpty) ...[
          _DayName(dayWords(d, today)),
          ...lines,
        ],
      if (_all) ..._undated(state, open),
    ];
    return SideSection(
      id: 'next',
      title: _all ? 'Coming Up' : 'Next 7 Days',
      icon: FLucideIcons.calendarDays,
      words: _all ? 'Show Less' : 'Show All',
      onAction: () => setState(() => _all = !_all),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [...parts, if (parts.isEmpty) const _Nothing('Nothing planned')],
      ),
    );
  }

  /// The to-dos without a day, then the done ones (how many; a tap shows them).
  List<Widget> _undated(CalBook state, List<Task> open) {
    final none = [
      for (final t in open)
        if (t.todo.due == null) t,
    ];
    final done = [
      for (final t in state.shownTasks)
        if (t.todo.done) t,
    ];
    final shown = showDone(ref), tokens = context.tokens;
    return [
      if (none.isNotEmpty) ...[
        const _DayName('No Date'),
        for (final t in none) TaskRow(t, key: ValueKey(t.id), draggable: true, look: TodoLook.line),
      ],
      if (done.isNotEmpty)
        FTappable(
          key: const Key('done-count'),
          onPress: () => toggleShowDone(ref),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.padding, vertical: tokens.gap),
            child: Text('${done.length} done', style: context.text.mutedXs),
          ),
        ),
      if (shown)
        for (final t in done) TaskRow(t, key: ValueKey(t.id), look: TodoLook.line),
    ];
  }
}

/// [day]'s events, then its to-dos, a line each.
List<Widget> _dayLines(CalBook state, DateTime day) => [
  for (final o in state.on(day)) EventLine(o, key: ValueKey((day, o.key)), day: day),
  for (final t in state.tasksDue(day))
    TaskRow(t, key: ValueKey(t.id), draggable: true, look: TodoLook.line, day: day),
];

class _DayName extends StatelessWidget {
  const _DayName(this.name);

  final String name;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      key: Key('group-$name'),
      padding: EdgeInsets.fromLTRB(tokens.padding, tokens.gap * 0.75, tokens.padding, 2),
      child: Semantics(header: true, child: Text(name, style: context.text.mutedXs.semiBold)),
    );
  }
}

class _Nothing extends StatelessWidget {
  const _Nothing(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: context.tokens.padding, vertical: context.tokens.gap),
    child: Text(text, style: context.text.mutedSm),
  );
}

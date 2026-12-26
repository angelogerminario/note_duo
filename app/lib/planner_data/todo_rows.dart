import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../design/design.dart';
import 'no_todos.dart';
import 'todo_row.dart';

/// How the done to-dos show under a list or Upcoming: all of them (`showDone`), else a row
/// saying how many (a tap shows them: `onShowDone`).
typedef DoneRows = ({bool showDone, VoidCallback onShowDone});

/// A to-do's row as a list of them shows it (the calendar's: [TodoRow] with its colour and its
/// drag).
typedef TodoRowBuilder = Widget Function(Todo todo);

/// Upcoming's rows: every list's open to-dos by day ([upcomingGroups]: the late ones, each day from
/// [today], those without a day), each group's heading, the to-dos with their lists (their day is
/// the heading's: only a late one says its own); then the done ones. [row] builds each.
List<Widget> upcomingRows(
  BuildContext context,
  TodoFile file,
  DateTime today,
  DoneRows done, {
  TodoRowBuilder? row,
}) {
  final all = file.all;
  final groups = upcomingGroups(all, today);
  final finished = [
    for (final t in all)
      if (t.done) t,
  ];
  final build = row ?? (t) => TodoRow(t, file: file, showList: true, showDay: t.isLate(localDateOf(today)));
  return [
    if (groups.isEmpty) NoTodos(key: const Key('upcoming-empty'), finished: finished.isNotEmpty),
    for (final g in groups) ...[TodoHeading(g.title, late: g.late), for (final t in g.items) build(t)],
    ..._done(context, file, finished, done, build),
  ];
}

/// A list's rows: its open to-dos in the file's order ([NoTodos] when there are none), then its done
/// ones; [row] builds each.
List<Widget> listRows(
  BuildContext context,
  TodoFile file,
  List<Todo> items,
  DoneRows done, {
  TodoRowBuilder? row,
}) {
  final build = row ?? (t) => TodoRow(t, file: file);
  return [
    if (items.every((t) => t.done)) NoTodos(key: const Key('list-empty'), finished: items.isNotEmpty),
    for (final t in items)
      if (!t.done) build(t),
    ..._done(
      context,
      file,
      [
        for (final t in items)
          if (t.done) t,
      ],
      done,
      build,
    ),
  ];
}

/// The to-dos as the rows of a list ([items]) or of Upcoming ([items] null) go down: what an arrow
/// key steps through.
List<Todo> todosInOrder(TodoFile file, DateTime today, {List<Todo>? items, required bool showDone}) {
  final all = items ?? file.all;
  return [
    if (items != null)
      ...items.where((t) => !t.done)
    else
      for (final g in upcomingGroups(all, today)) ...g.items,
    if (showDone) ...all.where((t) => t.done),
  ];
}

List<Widget> _done(
  BuildContext context,
  TodoFile file,
  List<Todo> finished,
  DoneRows done,
  TodoRowBuilder row,
) {
  if (finished.isEmpty) return const [];
  if (done.showDone) {
    return [const TodoHeading('Done'), for (final t in finished) row(t)];
  }
  return [
    FTappable(
      key: const Key('done-count'),
      onPress: done.onShowDone,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: context.tokens.padding, vertical: context.tokens.gap),
        child: Text('Show ${finished.length} done', style: context.text.sm.copyWith(color: context.tokens.link)),
      ),
    ),
  ];
}

/// A group's heading in Upcoming (a day, Late in red, No Date, Done); the
/// calendar's to-dos of a day too (internal 1164).
class TodoHeading extends StatelessWidget {
  const TodoHeading(this.title, {super.key, this.late = false, this.padding});

  final String title;
  final bool late;

  /// Round it (else the list's sides, room above).
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      key: key == null ? Key('group-$title') : null,
      padding: padding ?? EdgeInsets.fromLTRB(tokens.padding, tokens.padding, tokens.padding, 2),
      child: Text(title, style: context.text.sm.semiBold.copyWith(color: late ? tokens.named.red : null)),
    );
  }
}

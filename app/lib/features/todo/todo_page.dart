import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import 'todo_chips.dart';
import 'todo_home.dart';

/// Where the lists are on the To-do screen: in the sidebar beside it, in a column at the page's
/// left (the sidebar hidden, with room), or as chips over the to-dos (a phone, a narrow window).
enum ListsPlace {
  sidebar,
  column,
  chips;

  /// The width from which the lists and the page show side by side, and the lists' own.
  static const wide = 640.0, columnWidth = 280.0;

  static ListsPlace of(BuildContext context, double width) {
    if (ScreenChrome.maybeOf(context)?.sidebarBeside ?? false) return sidebar;
    return width >= wide ? column : chips;
  }
}

/// The To-do screen's body: the list or Upcoming on show, the lists where [place] says.
class TodoBody extends StatelessWidget {
  const TodoBody({super.key, required this.file, required this.list, required this.place, required this.row});

  final TodoFile file;

  /// The list on show; null: Upcoming.
  final int? list;
  final ListsPlace place;

  /// A to-do's row.
  final Widget Function(Todo todo, {required bool showList, required bool showDay}) row;

  @override
  Widget build(BuildContext context) {
    final key = list == null ? upcomingView : file.lists[list!].title;
    final page = TodoPage(key: ValueKey('page-$key'), file: file, list: list, row: row);
    return switch (place) {
      ListsPlace.sidebar => page,
      ListsPlace.column => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: ListsPlace.columnWidth,
            child: TodoHome(marked: key),
          ),
          Container(width: context.hairline, color: context.theme.colors.border),
          Expanded(child: page),
        ],
      ),
      ListsPlace.chips => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(vertical: context.tokens.gap / 2),
            child: TodoChips(shown: key),
          ),
          Expanded(child: page),
        ],
      ),
    };
  }
}

/// A list or Upcoming ([list] null): the field to add (into the list; Upcoming's into the first),
/// its to-dos (Upcoming's by day, with their lists), in a column of a comfortable width in the
/// middle of a wide page. Its name is the header's, over it.
class TodoPage extends ConsumerWidget {
  const TodoPage({super.key, required this.file, required this.list, required this.row});

  final TodoFile file;
  final int? list;
  final Widget Function(Todo todo, {required bool showList, required bool showDay}) row;

  /// The column's most width (times the size scale).
  static const column = 640.0;

  /// The room at each side of the column in a page this wide.
  static double sideOf(BuildContext context, double width) =>
      math.max(0, (width - column * context.tokens.scaling) / 2);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens, today = ref.watch(todayProvider);
    final shown = list == null ? null : file.lists[list!];
    final done = (showDone: showDone(ref), onShowDone: () => toggleShowDone(ref));
    final late = localDateOf(today);
    return KeptScroll(
      id: 'todo-page-${shown?.title ?? upcomingView}',
      builder: (context, controller) => LayoutBuilder(
        builder: (context, box) {
          final side = sideOf(context, box.maxWidth);
          return ListView(
            key: const Key('todo-page'),
            controller: controller,
            primary: false,
            padding: EdgeInsets.fromLTRB(side, 0, side, sideListEnd(context, tokens.padding * 3)),
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(tokens.padding, tokens.gap / 2, tokens.padding, tokens.gap),
                child: QuickAdd(key: ValueKey('add-${shown?.title}'), list: shown),
              ),
              if (shown == null)
                ...upcomingRows(
                  context,
                  file,
                  today,
                  done,
                  row: (t) => row(t, showList: true, showDay: t.isLate(late)),
                )
              else
                ...listRows(
                  context,
                  file,
                  shown.items,
                  done,
                  row: (t) => row(t, showList: false, showDay: true),
                ),
            ],
          );
        },
      ),
    );
  }
}

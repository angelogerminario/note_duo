import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import 'todo_view.dart';

/// Asks for a new list's name and adds it at `To-do.md`'s end.
Future<void> newList(BuildContext context, TodoEdits edits) async {
  if (await askName(context, title: 'New List') case final name?) await edits.addList(name);
}

/// What can be done to [list], as a menu's groups: Rename…, Delete… (the header's ⋯ for the list
/// shown, a long press or a right click on its row or chip). The view follows it.
List<FItemGroup> listActions(BuildContext context, WidgetRef ref, TodoList list, TodoEdits edits) {
  final view = ref.read(todoViewProvider.notifier);
  Future<void> rename() async {
    final name = await askName(context, title: 'Rename List', initial: list.title);
    if (name == null || name == list.title) return;
    edits.renameList(list, name);
    if (context.mounted && ref.read(todoViewProvider) == list.title) view.show(name);
  }

  Future<void> delete() async {
    if (!await confirmDeleteList(context, list.title, list.items.length)) return;
    edits.deleteList(list);
    if (context.mounted && ref.read(todoViewProvider) == list.title) view.show(upcomingView);
  }

  return [
    FItemGroup(
      children: [
        MenuAction(key: const Key('rename-list'), icon: AppIcons.rename, title: 'Rename…', onPress: rename),
      ],
    ),
    FItemGroup(
      children: [
        MenuAction(
          key: const Key('delete-list'),
          icon: AppIcons.delete,
          title: 'Delete…',
          destructive: true,
          onPress: delete,
        ),
      ],
    ),
  ];
}

/// [child] (a list's row or chip) with [listActions] on a long press or a right click.
class ListMenu extends ConsumerWidget {
  const ListMenu({super.key, required this.list, required this.edits, required this.child});

  final TodoList list;
  final TodoEdits? edits;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (edits) {
    null => child,
    final edits => AppContextMenu(menu: listActions(context, ref, list, edits), child: child),
  };
}

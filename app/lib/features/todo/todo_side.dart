import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'todo_home.dart';
import 'todo_view.dart';

/// The To-do screen's part of the sidebar, under the vault: search, Upcoming, the lists; a pick shows
/// it ([onPicked]: a phone's sidebar makes way for the page). Its last row scrolls up clear of the
/// sidebar's corner ([end]).
class TodoSide extends ConsumerWidget {
  const TodoSide({super.key, this.onPicked, this.end = 0});

  final VoidCallback? onPicked;
  final double end;

  @override
  Widget build(BuildContext context, WidgetRef ref) => KeyedSubtree(
    key: const Key('todo-side'),
    child: TodoHome(marked: ref.watch(todoViewProvider), onPicked: onPicked, end: end),
  );
}

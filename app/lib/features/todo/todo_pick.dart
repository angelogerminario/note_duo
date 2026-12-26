import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../../planner_data/planner_data.dart';

/// The to-do whose details show beside the list (with room), as `To-do.md` has it now. `serial`
/// tells a pick from the next one; the same to-do keeps its editor while it changes.
typedef TodoPick = ({Todo todo, TodoFollow follow, int serial});

/// The to-do picked on the To-do screen; null: none, or it went from `To-do.md`.
final todoPickProvider = NotifierProvider.autoDispose<TodoPickNow, TodoPick?>(TodoPickNow.new);

class TodoPickNow extends Notifier<TodoPick?> {
  int _serial = 0;

  /// Where the pick was among the to-dos shown, kept for when it leaves them (ticked, deleted): an
  /// arrow key goes on from there.
  int? _place;

  @override
  TodoPick? build() {
    ref.listen(todoFileProvider, (_, file) {
      final pick = stateOrNull;
      if (pick == null) return;
      final todo = file == null ? null : pick.follow.find(file);
      state = todo == null ? null : (todo: todo, follow: pick.follow, serial: pick.serial);
    });
    return null;
  }

  void pick(Todo todo) {
    final file = ref.read(todoFileProvider);
    if (file == null || state?.todo.at == todo.at) return;
    state = (todo: todo, follow: TodoFollow(todo, file), serial: ++_serial);
  }

  /// The details closed; an arrow key opens them again at the same place.
  void close() => state = null;

  /// Another list shown: its to-dos start at the top.
  void leave() {
    _place = null;
    state = null;
  }

  /// The to-do [by] rows down (up: negative) from the pick, or from where the last one was, among
  /// those [shown]; else the first or the last.
  void step(List<Todo> shown, int by) {
    if (shown.isEmpty) return;
    final at = state == null ? -1 : shown.indexWhere((t) => t.at == state!.todo.at);
    final to = at >= 0
        ? at + by
        : switch (_place) {
            // Gone from the rows: the one below has its place.
            final gap? => by > 0 ? gap + by - 1 : gap + by,
            null => by > 0 ? 0 : shown.length - 1,
          };
    pick(shown[to.clamp(0, shown.length - 1)]);
  }

  /// The rows [shown] now: the pick's place among them, while it is there.
  void placed(List<Todo> shown) {
    if (state case final pick?) {
      final at = shown.indexWhere((t) => t.at == pick.todo.at);
      if (at >= 0) _place = at;
    }
  }
}

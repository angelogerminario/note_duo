import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import 'todo_pick.dart';

/// The picked to-do's details at the To-do screen's right, its list in view beside them: the same
/// editor as a phone's sheet ([TodoEditor]). Another pick takes its place, what was typed for the
/// last one written.
class TodoDetails extends StatelessWidget {
  const TodoDetails({super.key, required this.pick, required this.onClose});

  final TodoPick? pick;
  final VoidCallback onClose;

  /// Its width, and the least the to-dos keep beside it (times the size scale).
  static const width = 320.0, leastPage = 380.0;

  /// Whether they fit beside each other in [room].
  static bool fits(BuildContext context, double room) => room >= (width + leastPage) * context.tokens.scaling;

  @override
  Widget build(BuildContext context) => switch (pick) {
    null => const SizedBox.shrink(),
    final pick => _Pane(pick: pick, onClose: onClose),
  };
}

class _Pane extends StatelessWidget {
  const _Pane({required this.pick, required this.onClose});

  final TodoPick pick;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    // Under the window's own buttons where they are at this end (Windows, Linux).
    final caption = (CaptionRoom.maybeOf(context)?.trailing ?? 0) > 0
        ? WindowCaption.maybeOf(context)?.height ?? 0.0
        : 0.0;
    return Container(
      key: const Key('todo-details'),
      width: TodoDetails.width * tokens.scaling,
      height: double.infinity,
      decoration: BoxDecoration(
        border: BorderDirectional(
          start: BorderSide(color: context.theme.colors.border, width: context.hairline),
        ),
      ),
      child: SafeArea(
        left: false,
        bottom: false,
        child: SingleChildScrollView(
          key: ValueKey(pick.serial),
          primary: false,
          padding: EdgeInsets.fromLTRB(
            tokens.padding,
            tokens.gap + caption,
            tokens.padding,
            sideListEnd(context, tokens.padding),
          ),
          child: TodoEditor(follow: pick.follow, beside: true, close: onClose),
        ),
      ),
    );
  }
}

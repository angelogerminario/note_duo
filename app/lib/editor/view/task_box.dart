import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/design.dart';
import 'editor_styles.dart';

/// The state a tap on a task's box gives: an open task gets done, a done or cancelled one opens
/// again.
String toggledTaskState(String state) => TaskStatus.of(state).isOpen ? 'x' : ' ';

/// The states a task's menu offers (`[ ]`, `[x]`, `[/]`, `[-]`, `[>]`, `[?]`).
const taskStates = [
  (' ', 'To Do'),
  ('x', 'Done'),
  ('/', 'In Progress'),
  ('-', 'Cancelled'),
  ('>', 'Deferred'),
  ('?', 'Question'),
];

/// A task's box: forui's checkbox for to do, done and in progress (checked with a minus: forui's has no
/// partial mark), the same box with the state's mark for the others. A tap toggles it; a long press (a right
/// click on the Mac) picks a state. Without [onState] (a read-only note) it only shows the state.
class TaskBox extends StatelessWidget {
  const TaskBox({super.key, required this.state, required this.styles, required this.onState});

  /// The character between the brackets.
  final String state;
  final EditorStyles styles;
  final ValueChanged<String>? onState;

  @override
  Widget build(BuildContext context) {
    final set = onState;
    final glyph = TaskGlyph(
      status: TaskStatus.of(state),
      styles: styles,
      onTap: set == null ? null : () => set(toggledTaskState(state)),
    );
    if (set == null) return glyph;
    return AppContextMenu(menu: taskStateMenu(state, set), child: glyph);
  }
}

/// The menu of a task's states, the current one marked.
List<FItemGroupMixin> taskStateMenu(String state, ValueChanged<String> onState) {
  final current = state == 'X' ? 'x' : state;
  return [
    FItemGroup(
      children: [
        for (final (value, label) in taskStates)
          MenuAction(title: label, checked: value == current, onPress: () => onState(value)),
      ],
    ),
  ];
}

/// How a task state looks.
class TaskGlyph extends StatelessWidget {
  const TaskGlyph({super.key, required this.status, required this.styles, this.onTap});

  final TaskStatus status;
  final EditorStyles styles;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (status case TaskStatus.todo || TaskStatus.done || TaskStatus.inProgress) {
      return FCheckbox(
        value: status != TaskStatus.todo,
        style: status == TaskStatus.inProgress
            ? const .delta(icon: FIcon(FLucideIcons.minus))
            : const .context(),
        // Drawn as usual in a read-only note: enabled, a tap does nothing.
        onChange: onTap == null ? null : (_) => onTap!(),
      );
    }
    final (Object mark, color) = switch (status) {
      TaskStatus.cancelled => (FLucideIcons.x, styles.dim),
      TaskStatus.deferred => (FLucideIcons.arrowRight, styles.named.orange),
      TaskStatus.question => ('?', styles.named.orange),
      _ => (FLucideIcons.ellipsis, styles.dim),
    };
    return FTappable(
      onPress: onTap,
      child: _MarkedBox(mark: mark, color: color),
    );
  }
}

/// The checkbox's empty box in [color], [mark] in it: an icon, or a character.
class _MarkedBox extends StatelessWidget {
  const _MarkedBox({required this.mark, required this.color});

  final Object mark;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final style = context.theme.checkboxStyle;
    final size = style.size;
    final box = style.decoration.base;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: switch (box) {
        ShapeDecoration(:final OutlinedBorder shape) => ShapeDecoration(
          shape: shape.copyWith(side: shape.side.copyWith(color: color)),
          color: box.color,
        ),
        _ => box,
      },
      child: switch (mark) {
        final IconData icon => Icon(icon, size: size * 0.7, color: color),
        final other => Text(
          '$other',
          textScaler: TextScaler.noScaling,
          style: TextStyle(fontSize: size * 0.7, height: 1, fontWeight: FontWeight.w700, color: color),
        ),
      },
    );
  }
}

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../../planner_data/planner_data.dart';

/// Over To-do: a to-do's notification tapped opens it, once `To-do.md` is read.
class TappedTodo extends ConsumerStatefulWidget {
  const TappedTodo({super.key, required this.open, required this.child});

  /// Shows a to-do: its details beside the list, or its panel.
  final void Function(Todo todo) open;
  final Widget child;

  @override
  ConsumerState<TappedTodo> createState() => _TappedTodoState();
}

class _TappedTodoState extends ConsumerState<TappedTodo> {
  @override
  void initState() {
    super.initState();
    ref
      ..listenManual(alertTapProvider, (_, _) => _later())
      ..listenManual(todoFileProvider, (_, _) => _later());
    _later();
  }

  void _later() {
    final tap = ref.read(alertTapProvider);
    if (tap == null || tap.kind != AlertKind.todo) return;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _open())
      ..ensureVisualUpdate();
  }

  void _open() {
    if (!mounted) return;
    final tap = ref.read(alertTapProvider), file = ref.read(todoFileProvider);
    if (tap == null || tap.kind != AlertKind.todo || file == null) return;
    ref.read(alertTapProvider.notifier).taken();
    final todo = file.all.where((t) => !t.done && t.title == tap.id).firstOrNull;
    if (todo != null) widget.open(todo);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

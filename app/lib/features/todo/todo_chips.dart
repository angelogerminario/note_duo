import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import 'todo_lists.dart';
import 'todo_view.dart';

/// Upcoming and the lists as one row of chips, a list with its open to-dos' count, that scrolls
/// sideways (a phone's page, over the to-dos); New List last. A tap shows one; a long press has its
/// menu. The one shown is kept in view.
class TodoChips extends ConsumerWidget {
  const TodoChips({super.key, required this.shown});

  /// The view on show ([todoViewProvider]).
  final String shown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final file = ref.watch(todoFileProvider) ?? TodoFile('');
    final edits = writableTodos(ref), tokens = context.tokens;
    void show(String view) => ref.read(todoViewProvider.notifier).show(view);
    return KeptScroll(
      id: 'todo-chips',
      builder: (context, controller) => SingleChildScrollView(
        key: const Key('todo-chips'),
        controller: controller,
        primary: false,
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: tokens.pageStart),
        child: Row(
          spacing: tokens.gap,
          children: [
            _Chip(
              key: const Key('chip-upcoming'),
              label: 'Upcoming',
              shown: shown == upcomingView,
              onPress: () => show(upcomingView),
            ),
            for (final l in file.lists)
              ListMenu(
                list: l,
                edits: edits,
                child: _Chip(
                  key: Key('chip-list-${l.title}'),
                  label: l.title,
                  count: l.open,
                  shown: shown == l.title,
                  onPress: () => show(l.title),
                ),
              ),
            if (edits != null)
              _Chip(
                key: const Key('chip-new-list'),
                icon: AppIcons.add,
                label: 'New List',
                onPress: () => newList(context, edits),
              ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatefulWidget {
  const _Chip({
    super.key,
    required this.label,
    this.icon,
    this.count,
    this.shown = false,
    required this.onPress,
  });

  final String label;
  final IconData? icon;
  final int? count;
  final bool shown;
  final VoidCallback onPress;

  @override
  State<_Chip> createState() => _ChipState();
}

class _ChipState extends State<_Chip> {
  @override
  void initState() {
    super.initState();
    if (widget.shown) _reveal(Duration.zero);
  }

  @override
  void didUpdateWidget(_Chip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shown && !oldWidget.shown) _reveal(context.glide);
  }

  void _reveal(Duration duration) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) Scrollable.ensureVisible(context, duration: duration, alignment: 0.5).ignore();
  });

  @override
  Widget build(BuildContext context) => PickPill(
    label: widget.label,
    icon: widget.icon,
    count: widget.count?.toString(),
    picked: widget.shown,
    onPress: widget.onPress,
  );
}

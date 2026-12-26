import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import 'todo_lists.dart';
import 'todo_search.dart';
import 'todo_view.dart';

/// Search, Upcoming and the lists (the sidebar's part; the page's left column while the sidebar is
/// hidden): a row each that shows it beside, "My Lists" as the app's sidebar rows (forui's, as the notes' files),
/// their open counts, + for a new one, a long press (a right click)
/// to rename or delete one.
class TodoHome extends ConsumerWidget {
  const TodoHome({super.key, this.marked, this.onPicked, this.end});

  /// The view shown beside it ([todoViewProvider]), marked; null: none.
  final String? marked;
  final VoidCallback? onPicked;

  /// The room after its last row; null: a page's.
  final double? end;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final file = ref.watch(todoFileProvider) ?? TodoFile('');
    final edits = writableTodos(ref), tokens = context.tokens;
    void pick(String view) {
      ref.read(todoViewProvider.notifier).show(view);
      onPicked?.call();
    }

    return TodoSearching(
      onPicked: onPicked,
      end: end,
      child: KeptScroll(
        id: 'todo-lists',
        builder: (context, controller) => CustomScrollView(
          controller: controller,
          primary: false,
          slivers: [
            SidebarSection(
              sliver: SliverToBoxAdapter(
                child: SidebarRowSlot(
                  child: FSidebarItem(
                    key: const Key('side-upcoming'),
                    icon: const Icon(AppIcons.calendar),
                    label: _Counted('Upcoming', file.all.where((t) => !t.done).length),
                    selected: marked == upcomingView,
                    onPress: () => pick(upcomingView),
                  ),
                ),
              ),
            ),
            SidebarSection(
              header: SidebarHeader(
                key: const Key('my-lists'),
                label: 'My Lists',
                action: edits == null ? null : const Icon(AppIcons.add),
                onAction: edits == null ? null : () => newList(context, edits),
              ),
              sliver: SliverList.list(
                children: [
                  for (final l in file.lists)
                    SidebarRowSlot(
                      child: ListMenu(
                        list: l,
                        edits: edits,
                        child: FSidebarItem(
                          key: Key('side-list-${l.title}'),
                          icon: const Icon(FLucideIcons.list),
                          label: _Counted(l.title, l.open),
                          selected: marked == l.title,
                          onPress: () => pick(l.title),
                        ),
                      ),
                    ),
                  if (file.lists.isEmpty) const SidebarHint('No lists'),
                ],
              ),
            ),
            SliverToBoxAdapter(child: SizedBox(height: end ?? sideListEnd(context, tokens.padding * 3))),
          ],
        ),
      ),
    );
  }
}

/// A row's name, its count at the end.
class _Counted extends StatelessWidget {
  const _Counted(this.title, this.count);

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: RowName(title)),
      Text('$count', style: context.text.mutedXs),
    ],
  );
}

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import 'todo_view.dart';

/// A search field over the lists ([child]), as Notes' and the Calendar's sidebars have; what it finds
/// takes their place.
class TodoSearching extends StatefulWidget {
  const TodoSearching({super.key, this.onPicked, this.end, required this.child});

  final VoidCallback? onPicked;

  /// The room after the last row; null: a page's.
  final double? end;
  final Widget child;

  @override
  State<TodoSearching> createState() => _TodoSearchingState();
}

class _TodoSearchingState extends State<TodoSearching> {
  final _query = TextEditingController();

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SidebarSearch(
          child: SearchBox(
            key: const Key('todo-search'),
            control: .managed(controller: _query),
            hint: 'Search to-dos',
            inRows: true,
          ),
        ),
        const SizedBox(height: sidebarListGap),
        Expanded(
          child: query.isEmpty
              ? widget.child
              : _Found(query: query, onPicked: widget.onPicked, end: widget.end),
        ),
      ],
    );
  }
}

/// Every list's open to-dos with [query] in their words, place or notes. A tap shows one in its
/// list, open.
class _Found extends ConsumerWidget {
  const _Found({required this.query, required this.onPicked, required this.end});

  final String query;
  final VoidCallback? onPicked;
  final double? end;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final file = ref.watch(todoFileProvider) ?? TodoFile(''), today = ref.watch(todayProvider);
    final tokens = context.tokens;
    final found = searchPlanner(query, const [], file.all.where((t) => !t.done), today).todos;
    if (found.isEmpty) {
      return Padding(
        padding: EdgeInsets.all(tokens.padding),
        child: Text(nothingFound(query), style: context.text.mutedSm),
      );
    }
    return ListView(
      key: const Key('todo-found'),
      primary: false,
      padding: EdgeInsets.only(bottom: end ?? sideListEnd(context, tokens.padding * 3)),
      children: [
        for (final t in found)
          TodoRow(
            t,
            file: file,
            showList: true,
            onOpen: () {
              ref.read(todoViewProvider.notifier).show(file.lists[t.list].title);
              showPlanned(ref, AlertKind.todo, id: t.title, day: today);
              onPicked?.call();
            },
          ),
      ],
    );
  }
}

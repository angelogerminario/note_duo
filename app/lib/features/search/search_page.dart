import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import '../../services/services.dart';
import '../../workspace/workspace.dart';
import 'vault_search.dart';

const _todos = 'todos', _events = 'events';

/// How many events and to-dos it lists, the best of them before their own button is picked.
const _plannedLimit = 50, _best = 5;

/// A phone's search, part of Home as the sidebar's is of the sidebar: its
/// field stays over [page] in Home's own [frame]; a tap only brings the keyboard, and once something
/// is typed the page gives way to what the vault's files say ([VaultSearch]), the open
/// to-dos and the events, with a button for each kind and for where it was found. A note opens; a
/// to-do and an event open on their screens. No commands here.
class HomeSearch extends ConsumerStatefulWidget {
  const HomeSearch({
    super.key,
    required this.session,
    required this.frame,
    required this.fieldPadding,
    required this.controller,
    required this.page,
  });

  final VaultSession session;
  final Widget Function(Widget field) frame;
  final EdgeInsets fieldPadding;

  /// What is typed; it stays after a pick, until it is cleared.
  final TextEditingController controller;
  final Widget page;

  @override
  ConsumerState<HomeSearch> createState() => _HomeSearchState();
}

class _HomeSearchState extends ConsumerState<HomeSearch> {
  late VaultSearch _search = _searchOf();
  bool _listening = false;

  VaultSearch _searchOf() => VaultSearch(
    context,
    widget.session,
    items: () => ref.read(vaultItemsProvider.future),
    open: (path) => ref.read(workspaceProvider.notifier).open(Destination.open(path, path.kind)),
  );

  @override
  void didUpdateWidget(HomeSearch old) {
    super.didUpdateWidget(old);
    if (old.session != widget.session) _search = _searchOf();
  }

  /// From the first letter on: read once, not at each.
  void _listen() {
    if (_listening) return;
    _listening = true;
    ref.listenManual(vaultItemsProvider, (_, _) {});
    ref.listenManual(plannerSearchProvider, (_, _) {});
  }

  Stream<List<CommandGroup>> _results(String query) async* {
    final q = query.trim();
    if (q.isEmpty) return;
    _listen();
    final planned = await _planned(ref, q);
    // The vault's events and To-do.md are found as what they are, not as their notes too.
    final asEvents = {for (final o in planned.events) o.event.id};
    bool isPlanned(VaultPath path) =>
        asEvents.contains(path.value) || (path.value == todoPath && planned.todos.isNotEmpty);
    final names = [
      for (final n in await _search.names(q))
        if (!isPlanned(n.path)) n,
    ];
    yield [_search.nameGroup(names, q)];
    final texts = await _search.textGroup(q, names, leaveOut: isPlanned);
    if (!mounted) return;
    yield [
      texts,
      _todoGroup(ref, planned.todos, q, planned.today),
      _eventGroup(ref, planned.events, q, planned.today),
    ];
  }

  @override
  Widget build(BuildContext context) => CommandSearch(
    hint: 'Search',
    results: _results,
    emptyPicture: const CatPicture(CatEyes.aside),
    filters: const [
      ...vaultFilters,
      CommandFilter(_todos, 'To-dos', cap: _plannedLimit),
      CommandFilter(_events, 'Events', cap: _plannedLimit),
    ],
    frame: widget.frame,
    fieldPadding: widget.fieldPadding,
    controller: widget.controller,
    page: widget.page,
  );
}

typedef _Planned = ({List<Occurrence> events, List<({Todo todo, String list})> todos, DateTime today});

/// The to-dos and events with [query], once the vault's events are read.
Future<_Planned> _planned(WidgetRef ref, String query) async {
  try {
    await ref.read(eventNotesProvider.future);
  } on Object {
    // Unreadable now: the others are still found.
  }
  final search = ref.read(plannerSearchProvider), found = search.find(query);
  return (events: found.events, todos: found.todos, today: search.today);
}

CommandGroup _todoGroup(
  WidgetRef ref,
  List<({Todo todo, String list})> todos,
  String query,
  DateTime today,
) => (
  label: 'To-dos',
  entries: [
    for (final (i, (:todo, :list)) in todos.take(_plannedLimit).indexed)
      CommandEntry(
        key: ValueKey('search-todo:${todo.at}'),
        icon: FLucideIcons.circle,
        title: MatchedText(todo.title, matches: MatchedText.find(todo.title, query)),
        subtitle: _line([
          list,
          if (todo.due case final due?) dayWords(DateTime(due.year, due.month, due.day), today),
        ]),
        filters: const {_todos},
        more: i >= _best,
        onPress: () => showPlanned(ref, AlertKind.todo, id: todo.title, day: today),
      ),
  ],
);

CommandGroup _eventGroup(WidgetRef ref, List<Occurrence> events, String query, DateTime today) => (
  label: 'Events',
  entries: [
    for (final (i, o) in events.take(_plannedLimit).indexed)
      CommandEntry(
        key: ValueKey('search-event:${o.event.id}'),
        icon: AppIcons.calendar,
        title: MatchedText(o.event.title, matches: MatchedText.find(o.event.title, query)),
        subtitle: _line([dayWords(o.day, today), if (!o.event.allDay) deviceClock(o.start)]),
        filters: const {_events},
        more: i >= _best,
        onPress: () => showPlanned(ref, AlertKind.event, id: o.event.id, day: o.day),
      ),
  ],
);

Widget _line(List<String> words) => Text(words.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis);

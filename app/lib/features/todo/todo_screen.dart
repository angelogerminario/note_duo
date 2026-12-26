import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import '../../workspace/workspace.dart';
import 'tapped_todo.dart';
import 'todo_details.dart';
import 'todo_header.dart';
import 'todo_lists.dart';
import 'todo_page.dart';
import 'todo_pick.dart';
import 'todo_view.dart';

/// The To-do screen (only `To-do.md`'s own list): its header (the name of the list on show, over the
/// list; on a phone "To-do"; Show Done; ⋯ with Open To-do.md, New List and what can be done to the
/// list), the to-dos ([TodoBody]). With room a tap picks a to-do and its details show at the right
/// ([TodoDetails]): ↑ and ↓ pick another, Space ticks it, Esc closes them. Without, a tap opens them
/// in a panel.
class TodoScreen extends ConsumerStatefulWidget {
  const TodoScreen({super.key});

  @override
  ConsumerState<TodoScreen> createState() => _TodoScreenState();
}

class _TodoScreenState extends ConsumerState<TodoScreen> {
  /// The to-dos' own focus while one is picked: the arrows and Space are for them.
  final _keys = FocusNode(debugLabel: 'to-dos', skipTraversal: true);

  /// Whether the details have room beside the list, as last laid out.
  bool _room = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_focusMoved);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focusMoved);
    _keys.dispose();
    super.dispose();
  }

  /// A field of the details left for nothing else (a click beside it): the arrows are the list's
  /// again.
  void _focusMoved() {
    final now = FocusManager.instance.primaryFocus;
    if (!_room || now is! FocusScopeNode || now != _keys.enclosingScope) return;
    if (ref.read(todoPickProvider) != null) _keys.requestFocus();
  }

  TodoPickNow get _pick => ref.read(todoPickProvider.notifier);

  /// The to-dos on show, from the top.
  List<Todo> _shown() {
    final file = ref.read(todoFileProvider);
    if (file == null) return const [];
    final list = shownList(file, ref.read(todoViewProvider));
    return todosInOrder(
      file,
      ref.read(todayProvider),
      items: list == null ? null : file.lists[list].items,
      showDone: ref.read(showDonePreference.provider),
    );
  }

  void _open(Todo todo) {
    if (!_room) {
      editTodo(context, todo);
      return;
    }
    _pick
      ..pick(todo)
      ..placed(_shown());
    _keys.requestFocus();
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (!_room || event is KeyUpEvent) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    if (keys.isMetaPressed || keys.isControlPressed || keys.isAltPressed) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (!node.hasPrimaryFocus) {
      // Esc leaves a field of the details for the to-dos.
      final field = FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>();
      if (key != LogicalKeyboardKey.escape || field == null) return KeyEventResult.ignored;
      _keys.requestFocus();
      return KeyEventResult.handled;
    }
    switch (key) {
      case LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.arrowUp:
        final shown = _shown();
        _pick
          ..step(shown, key == LogicalKeyboardKey.arrowDown ? 1 : -1)
          ..placed(shown);
      case LogicalKeyboardKey.space when event is KeyDownEvent:
        final todo = ref.read(todoPickProvider)?.todo;
        if (todo == null) return KeyEventResult.ignored;
        _pick.placed(_shown());
        ref.read(todoEditsProvider)?.toggle(todo);
      case LogicalKeyboardKey.escape when ref.read(todoPickProvider) != null:
        _pick.close();
      case _:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final file = ref.watch(todoFileProvider), view = ref.watch(todoViewProvider);
    final pick = ref.watch(todoPickProvider);
    ref.listen(todoViewProvider, (_, _) => _pick.leave());
    return LayoutBuilder(
      builder: (context, box) {
        final place = ListsPlace.of(context, box.maxWidth);
        _room = TodoDetails.fits(
          context,
          box.maxWidth - (place == ListsPlace.column ? ListsPlace.columnWidth : 0),
        );
        final picked = _room ? pick : null;
        final list = file == null ? null : shownList(file, view);
        final page = ScreenPage(
          key: const Key('todo-screen'),
          header: _header(context, file, list, place),
          body: file == null
              ? const Center(child: FCircularProgress(key: Key('todo-opening')))
              : TodoBody(
                  file: file,
                  list: list,
                  place: place,
                  row: (todo, {required showList, required showDay}) => _InView(
                    picked: picked?.todo.at == todo.at,
                    child: TodoRow(
                      todo,
                      file: file,
                      showList: showList,
                      showDay: showDay,
                      picked: picked?.todo.at == todo.at,
                      onOpen: () => _open(todo),
                    ),
                  ),
                ),
        );
        final caption = CaptionRoom.maybeOf(context);
        return TappedTodo(
          open: _open,
          child: Focus(
            focusNode: _keys,
            onKeyEvent: _key,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  // The window's buttons at the far end are over the details, once they show.
                  child: CaptionRoom(
                    leading: caption?.leading ?? 0,
                    trailing: picked == null ? caption?.trailing ?? 0 : 0,
                    child: page,
                  ),
                ),
                if (_room) TodoDetails(pick: picked, onClose: () => _pick.close()),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _header(BuildContext context, TodoFile? file, int? list, ListsPlace place) {
    final edits = writableTodos(ref), done = showDone(ref);
    final phone = ScreenChrome.maybeOf(context)?.phone ?? false;
    final shown = list == null ? null : file!.lists[list];
    final note = FItemGroup(
      children: [
        MenuAction(
          key: const Key('open-todo-note'),
          icon: AppIcons.note,
          title: 'Open To-do.md',
          onPress: file == null || file.text.isEmpty
              ? null
              : () => ref.read(workspaceProvider.notifier).open(NoteDestination(todoNotePath)),
        ),
        MenuAction(
          key: const Key('new-list'),
          icon: FLucideIcons.listPlus,
          title: 'New List…',
          onPress: edits == null ? null : () => newList(context, edits),
        ),
      ],
    );
    final actions = [
      HeaderButton(
        key: const Key('show-done'),
        icon: done ? AppIcons.hide : AppIcons.show,
        label: done ? 'Hide Done' : 'Show Done',
        onPress: () => toggleShowDone(ref),
      ),
      Builder(
        builder: (button) => HeaderButton(
          key: const Key('todo-more'),
          icon: AppIcons.more,
          label: 'More',
          onPress: () => showMenuOverlay(
            context: button,
            key: const Key('todo-more-menu'),
            menu: [note, if (shown != null && edits != null) ...listActions(context, ref, shown, edits)],
          ),
        ),
      ),
    ];
    if (phone) return ScreenHeader(title: 'To-do', actions: actions);
    return TodoHeader(
      title: file == null ? 'To-do' : shown?.title ?? 'Upcoming',
      from: place == ListsPlace.column ? ListsPlace.columnWidth : 0,
      actions: actions,
    );
  }
}

/// A to-do's row, scrolled into view when an arrow key picks it.
class _InView extends StatefulWidget {
  const _InView({required this.picked, required this.child});

  final bool picked;
  final Widget child;

  @override
  State<_InView> createState() => _InViewState();
}

class _InViewState extends State<_InView> {
  @override
  void didUpdateWidget(_InView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.picked || oldWidget.picked) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final edge in [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        Scrollable.ensureVisible(context, alignmentPolicy: edge).ignore();
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

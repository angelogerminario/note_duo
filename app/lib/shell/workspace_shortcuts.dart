import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../features/calendar/calendar.dart';
import '../workspace/workspace.dart';
import 'app_commands.dart';
import 'app_keys.dart';
import 'app_screen.dart';
import 'command_list.dart';

/// The workspace's keys ([AppKeys]): ⌘N new note, ⌘O the quick switcher, ⌘P the command palette, ⌘T
/// new tab, ⌘W close, ⇧⌘T reopen the last closed tab, ⌘[ / ⌘] back and forward, ⇧⌘H home, ⌃⇥ / ⌃⇧⇥
/// next and previous tab, ⌘1–8 a tab by its place and ⌘9 the last one (on the Calendar its views,
/// as in its tabs: Week, Month; on a phone Schedule, 3 Days, Month), ⌃1–⌃3 the screens
/// (Notes, To-do, Calendar), ⌘F find in this page (⌘G, ⇧⌘G its next and previous match), ⌃⌘S the
/// sidebar (as the Mac's Show/Hide Sidebar), ⌘, Settings. They work while focus is anywhere in
/// [child], and the workspace takes the focus back whenever it is left on the page itself. Windows
/// and Linux have Ctrl in ⌘'s place and a few keys of their own ([AppKeys]). A command's key runs it as
/// the palette does, only while it applies ([runCommand]).
class WorkspaceShortcuts extends ConsumerStatefulWidget {
  const WorkspaceShortcuts({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<WorkspaceShortcuts> createState() => _WorkspaceShortcutsState();
}

class _WorkspaceShortcutsState extends ConsumerState<WorkspaceShortcuts> {
  final _focus = FocusNode(debugLabel: 'Workspace');

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_keepFocus);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_keepFocus);
    _focus.dispose();
    super.dispose();
  }

  /// A sheet or menu leaves the focus on the page's scope rather than inside it, where no key
  /// reaches the bindings: take it back.
  void _keepFocus() {
    final scope = _focus.enclosingScope;
    if (scope != null && FocusManager.instance.primaryFocus == scope) _focus.requestFocus();
  }

  /// ⌘1–⌘9: a tab, or on the Calendar a view.
  void _numbered(int n) {
    if (ref.read(appScreenProvider) != AppScreen.calendar) {
      ref.read(workspaceProvider.notifier).activateTab(n);
      return;
    }
    final wide = !ShellMetrics.isCompact(MediaQuery.sizeOf(context).width);
    final views = wide ? CalView.wide : CalView.phone;
    if (n <= views.length) ref.read(calStateProvider).showView(views[n - 1], wide: wide);
  }

  /// ⌘G, ⇧⌘G: the next or the previous match of an open find bar.
  void _step(int by) {
    final find = activePageFind(ref);
    if (find == null || !find.isOpen) return;
    by > 0 ? find.next() : find.previous();
  }

  @override
  Widget build(BuildContext context) {
    void run(String id) => runCommand(context, ref, id);
    return CallbackShortcuts(
      bindings: withCtrlToo({
        for (final MapEntry(key: id, value: key) in AppKeys.commands.entries) key: () => run(id),
        // Where there is nothing to find in the page: the quick switcher.
        AppKeys.find: () => findInPage(context, ref),
        AppKeys.findNext: () => _step(1),
        AppKeys.findPrevious: () => _step(-1),
        AppKeys.palette: () => openCommandPalette(context, ref),
        for (var n = 1; n <= 9; n++) AppKeys.tab(n): () => _numbered(n),
      }),
      child: Focus(focusNode: _focus, autofocus: true, child: widget.child),
    );
  }
}

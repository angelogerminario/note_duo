import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart' show VaultWatching;

import '../design/design.dart';
import '../features/calendar/calendar.dart';
import '../features/todo/todo.dart';
import '../git_ui/sync_status.dart';
import '../services/services.dart';
import '../workspace/workspace.dart';
import 'adaptive_shell.dart';
import 'alert_screens.dart';
import 'app_screen.dart';
import 'find_box.dart';
import 'home_new.dart';
import 'incoming_screens.dart';
import 'link_screens.dart';
import 'mac_menu_bar.dart';
import 'page_frame.dart';
import 'page_header.dart';
import 'pane_glide.dart';
import 'pane_split.dart';
import 'phone_frame.dart';
import 'screen_bar_layer.dart';
import 'shell_inspector.dart';
import 'shell_sidebar.dart';
import 'shell_state.dart';
import 'sidebar_toggle.dart';
import 'slide_edges.dart';
import 'status_bar_axis.dart';
import 'tab_page.dart';
import 'tab_strip.dart';
import 'workspace_shortcuts.dart';

/// The open vault: the sidebar and, beside or over it ([AdaptiveShell]), the screen on show
/// ([AppScreen], picked on the sidebar's bar, kept alive and morphed by [ScreenStack]): Notes is
/// one side or two ([PaneSplit]), each its tabs over the active tab's header and page, 1 px rules
/// between them (internal FORUI L7–L8); To-do and Calendar are pages of their own, the sidebar's button
/// in their header ([ScreenChrome]). The Mac's menu bar ([WorkspaceMenuBar]). The tabs are written
/// to the device when the app goes to the background (and shortly after each change).
class WorkspaceScreen extends ConsumerStatefulWidget {
  const WorkspaceScreen({super.key, required this.session});

  final VaultSession session;

  @override
  ConsumerState<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends ConsumerState<WorkspaceScreen> {
  late final AppLifecycleListener _lifecycle;

  /// Each page's key, by its history entry: the page keeps its state (the caret, the scroll)
  /// as the window crosses the phone's width (the Duo folding) and its frame changes.
  final _pages = <int, GlobalKey>{};

  /// Another screen picked, or the sidebar shown, builds none of these again.
  final _sidebar = MadeOnce(), _side = MadeOnce(), _notesPage = MadeOnce();

  /// Whether a phone's Home shows what its + makes.
  final _newOpen = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    // The notes too: one no page shows (the to-dos, a note closed before it could be saved) has
    // no editor to do it.
    void flush() {
      unawaited(ref.read(workspaceProvider.notifier).flush());
      unawaited(widget.session.saveAll());
    }

    _lifecycle = AppLifecycleListener(
      onInactive: flush,
      onHide: () {
        flush();
        widget.session.vault.watchSeldom(true);
      },
      onShow: () => widget.session.vault.watchSeldom(false),
      onPause: flush,
      onExitRequested: _beforeExit,
    );
  }

  /// A desktop's window closing (or ⌘Q) while the app still has the focus: what was typed in the
  /// last moments is written first ([saveBeforeExit]).
  Future<AppExitResponse> _beforeExit() =>
      saveBeforeExit([ref.read(workspaceProvider.notifier).flush, widget.session.saveAll]);

  @override
  void dispose() {
    _lifecycle.dispose();
    _newOpen.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(workspaceProvider).value;
    // The screen last open is in the device's preferences: none shows before they are read.
    final preferences = ref.watch(devicePreferencesProvider.select((p) => p.hasValue || p.hasError));
    final background = context.theme.colors.background;
    if (workspace == null || !preferences) {
      return StatusBarAxis(
        child: ColoredBox(
          color: background,
          child: const Center(child: FCircularProgress(key: Key('workspace-opening'))),
        ),
      );
    }
    final tab = workspace.activeTab;
    final screen = ref.watch(appScreenProvider);
    final sidebarBeside = ref.watch(shellProvider.select((s) => s.compact == false && s.regularSidebarShown));
    final notes = screen == AppScreen.notes;
    // A phone's own layout (internal 1079): the bar of screens at the bottom, ☰ beside it; Home
    // is the sidebar's page.
    final phone = ShellMetrics.isCompact(MediaQuery.sizeOf(context).width);
    final home = phone && notes && tab.destination is HomeDestination;
    // A phone's tabs keep its history (internal 1177, 1178): after this frame (a provider can't
    // change while widgets build).
    if (ref.read(phoneHistoryProvider) != phone) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(phoneHistoryProvider.notifier).set(phone);
      });
    }
    // A page anywhere in a tab's history keeps its key: a swipe back builds the one before.
    final shown = {
      for (final t in workspace.allTabs)
        for (final e in t.history) e.id,
    };
    _pages.removeWhere((id, _) => !shown.contains(id));
    final page = ColoredBox(
      color: background,
      child: SyncLifecycle(
        child: IncomingScreens(
          root: widget.session.root,
          child: AlertScreens(
            child: LinkScreens(
              child: WorkspaceShortcuts(
                child: WorkspaceMenuBar(
                  child: AdaptiveShell(
                    pageSwipe: (!notes || tab.destination is! CanvasDestination) && !home,
                    // A phone's Notes has no drawer: Home is the sidebar's page, the left edge goes back.
                    drawer: !phone || !notes,
                    pageBar: !notes || tab.destination is! CanvasDestination,
                    inspectorAllowed: notes,
                    sidebar: _sidebar((
                      widget.session,
                      tab.destination,
                    ), () => ShellSidebar(session: widget.session, destination: tab.destination)),
                    sidebarBar: phone
                        ? null
                        : appScreenBar(
                            item: FloatingNavBar.itemFor(context.tokens.scaling),
                            selected: screen,
                            onSelect: (s) {
                              ref.read(appScreenProvider.notifier).go(s);
                              // A phone's sidebar gives the screen picked the room.
                              ref.read(shellProvider.notifier).showPage();
                            },
                          ),
                    inspector: _side(workspace, () => ShellInspector(tab: tab)),
                    page: _withNav(
                      phone: phone,
                      screen: screen,
                      tab: tab,
                      child: _Chrome(
                        sidebarBeside: sidebarBeside,
                        phone: phone,
                        child: ScreenStack<AppScreen>(
                          current: screen,
                          place: (s) => s.index,
                          builder: (context, s) => switch (s) {
                            AppScreen.notes => _notesPage((
                              workspace,
                              phone,
                              widget.session,
                            ), () => _notes(workspace, phone: phone)),
                            AppScreen.todo => const TodoScreen(),
                            AppScreen.calendar => const CalendarScreen(),
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    // Android's Back (internal 1285): another screen goes to Notes, a page back as its ‹ does; only
    // from Home (with room, a tab's first page) does it leave the app, its search closed first.
    final step = ref.watch(pageBackProvider(tab.current.id));
    return ListenableBuilder(
      listenable: step,
      builder: (context, page) => PopScope(
        canPop: notes && (phone ? home && !step.has : !tab.canGoBack),
        onPopInvokedWithResult: (left, _) {
          if (left) return;
          if (!notes) return ref.read(appScreenProvider.notifier).go(AppScreen.notes);
          if (phone && step.back()) return;
          ref.read(workspaceProvider.notifier).goBack();
        },
        child: page!,
      ),
      child: page,
    );
  }

  /// On a phone, the screen's page with the bar of screens over its bottom ([PhoneNav], internal 1079),
  /// out of the screens' morph so it stays as they change. In Notes only on Home (internal 1181): a
  /// page opened slides it away; To-do and Calendar keep it, ☰ beside it for their sidebars (Notes'
  /// sidebar is Home), Home a + ([HomeNewButton], the page dimmed while it is open). Notes picked again
  /// goes Home. The page keeps room at its bottom for it ([BarRoom]).
  Widget _withNav({
    required bool phone,
    required AppScreen screen,
    required WorkspaceTab tab,
    required Widget child,
  }) {
    final notes = screen == AppScreen.notes;
    final home = notes && tab.destination is HomeDestination;
    final away = notes && !home;
    // On a phone a page's status bar stands beside the camera (the Duo's column), Home's, To-do's
    // and Calendar's is the row at the top (internal 1091); with room (the unfolded Duo) it is
    // beside the camera on every screen, as before: the row would be an empty band (internal
    // 1103). A canvas and a PDF have a page's top too (internal 1187).
    return StatusBarAxis(
      page: away,
      child: Stack(
        fit: StackFit.expand,
        children: [
          BarRoom(room: phone && !away ? PhoneNav.room(context) : 0, child: child),
          if (phone) ...[
            HomeDim(open: _newOpen),
            PhoneNav(
              bar: appScreenBar(
                item: PhoneNav.item,
                selected: screen,
                onSelect: (s) => ref.read(appScreenProvider.notifier).go(s),
                onReselect: notes && !home ? () => ref.read(workspaceProvider.notifier).goHome() : null,
              ),
              onMenu: notes ? null : () => ref.read(shellProvider.notifier).toggleSidebar(),
              end: notes && !widget.session.readOnly
                  ? HomeNewButton(session: widget.session, open: _newOpen)
                  : null,
              hidden: away,
            ),
          ],
        ],
      ),
    );
  }

  /// Notes: one side or two, each its tabs over the active tab's header and page; on a phone
  /// the page under its bar ([PhoneFrame]).
  Widget _notes(Workspace workspace, {required bool phone}) => PaneSplit(
    workspace: workspace,
    pane: (context, index, look) {
      final tab = workspace.panes[index].activeTab;
      Widget pageFor(WorkspaceTab tab, HistoryEntry entry) => TabPage(
        key: _pages.putIfAbsent(entry.id, () => GlobalKey(debugLabel: 'page ${entry.id}')),
        session: widget.session,
        tabId: tab.id,
        entry: entry,
      );
      final body = pageFor(tab, tab.current);
      if (phone) return PhoneFrame(workspace: workspace, tab: tab, body: body, pageFor: pageFor);
      return PageFrame(
        focused: look.focused,
        tabs: TabStrip(workspace: workspace, pane: index, focused: look.focused, merged: look.merged),
        // Home has no path to show: its buttons are in the tabs' row.
        header: [
          if (tab.destination is! HomeDestination)
            PageHeader(session: widget.session, tab: tab, focused: look.focused),
        ],
        body: PaneGlide(
          workspace: workspace,
          tab: tab,
          child: FindOver(tab: tab, child: body),
        ),
      );
    },
  );
}

/// What the shell gives To-do's and Calendar's headers: the sidebar's button while the sidebar is away
/// (open, it is in the sidebar's own top row).
class _Chrome extends StatelessWidget {
  const _Chrome({required this.sidebarBeside, required this.phone, required this.child});

  final bool sidebarBeside, phone;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: SlideEdges.sidebarBesideOf(context),
    child: child,
    builder: (context, beside, child) => ScreenChrome(
      sidebarBeside: sidebarBeside,
      // A phone's screens have a large title, ☰ beside the bar of screens.
      phone: phone,
      leading: beside ? null : const SidebarToggle(key: Key('screen-toggle-sidebar')),
      atEdge: SlideEdges.maybeOf(context) == null
          ? null
          : ({required given, required child}) =>
                AtEdge(button: beside ? 0 : given + SidebarToggle.widthOf(context), child: child),
      child: child!,
    ),
  );
}

/// Runs [saves] together, then lets the app close. Never for long ([limit]): a disk that doesn't
/// answer can't keep the window open, nor can a save that failed, since Windows and Linux keep
/// the window open when the answer is an error (internal 1346).
Future<AppExitResponse> saveBeforeExit(
  List<Future<void> Function()> saves, {
  Duration limit = const Duration(seconds: 5),
}) async {
  try {
    await Future.wait([
      for (final save in saves) Future.sync(save),
    ]).timeout(limit, onTimeout: () => const []);
  } on Object {
    // Closed all the same: what couldn't be written now can't be later either.
  }
  return AppExitResponse.exit;
}

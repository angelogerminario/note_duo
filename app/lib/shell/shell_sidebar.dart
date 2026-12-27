import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../features/calendar/calendar.dart';
import '../features/library/library.dart';
import '../features/todo/todo.dart';
import '../services/services.dart';
import '../workspace/workspace.dart';
import 'app_commands.dart';
import 'app_menus.dart';
import 'app_screen.dart';
import 'library_sections.dart';
import 'shell_state.dart';
import 'sidebar_corner.dart';
import 'sidebar_toggle.dart';
import 'sidebar_update.dart';

/// The sidebar (internal DESIGN §6, internal FORUI L2, L3, internal 255): forui's [FSidebar] with the
/// vault at the top ([VaultHeader]) on every screen; under them the screen's own part,
/// changing with the screen, at once ([ScreenStack], each kept as it was): Notes' Search (the
/// quick switcher), Home, Commands (the palette, for touch) and Settings, and the library's sections:
/// Pinned (a writable vault, or one with pins), Files (the tree) and Tags (when the notes have
/// some); To-do's lists; Calendar's calendars.
///
/// A row opens in the active tab, which in a compact window slides the sidebar's drawer away.
class ShellSidebar extends ConsumerStatefulWidget {
  const ShellSidebar({super.key, required this.session, required this.destination});

  final VaultSession session;

  /// The active tab's page, marked in the list.
  final Destination destination;

  @override
  ConsumerState<ShellSidebar> createState() => _ShellSidebarState();
}

class _ShellSidebarState extends ConsumerState<ShellSidebar> {
  /// Another screen picked builds no row of Notes' list again.
  final _notes = MadeOnce();

  @override
  Widget build(BuildContext context) {
    final ShellSidebar(:session, :destination) = widget;
    final gap = context.tokens.gap;
    final screen = ref.watch(appScreenProvider);
    // A drawer (a compact window): the vault in the top band, on Home's line (internal 1166),
    // in the camera's row on the folded Duo (internal 1100).
    final compact = ShellMetrics.isCompact(MediaQuery.sizeOf(context).width);
    final band = TopBand.inRowOf(context) || compact;
    // Under the Mac's window buttons: a row as high as the page's bar beside it, on its line.
    final underButtons = !band && SidebarCaptionRow.shows(context);
    // The sync's rows as wide as the list's.
    final list = context.theme.sidebarStyle.groupStyle.padding.resolve(TextDirection.ltr);
    final rowsPadding = EdgeInsets.only(
      left: math.max(0.0, list.left - gap),
      right: math.max(0.0, list.right - gap),
    );
    return FSidebar.raw(
      key: const Key('sidebar'),
      // As wide as its column (forui's is 256 wide), no line at its end (the column draws it),
      // the list down to the bottom edge (forui's 8 below it is room inside it instead); each
      // screen's part keeps its own room under the header.
      // In the top band the header keeps no room of forui's above it (it is the band's row).
      style: .delta(
        constraints: const BoxConstraints(),
        decoration: const .boxDelta(border: Border()),
        contentPadding: const .value(EdgeInsets.zero),
        headerPadding: band || underButtons ? const .value(EdgeInsets.zero) : null,
      ),
      header: band
          // A drawer: the vault on the band's line (on the folded Duo the camera's, short of it),
          // as Home's.
          ? Padding(
              padding: EdgeInsets.fromLTRB(gap, TopBand.paddingOf(context).top, gap, 0),
              child: VaultHeader(
                session: session,
                rowsPadding: rowsPadding,
                height: TopBand.rowHeightOf(context),
                buttonPadding: EdgeInsets.symmetric(horizontal: gap * 1.25, vertical: gap / 2),
                rowPadding: EdgeInsets.only(
                  left: math.max(0.0, TopBand.cameraRoomOf(context).left - gap),
                  right: math.max(0.0, TopBand.cameraRoomOf(context).right - gap),
                ),
              ),
            )
          : Padding(
              padding: EdgeInsets.fromLTRB(gap, underButtons ? 0 : gap, gap, 0),
              child: VaultHeader(
                session: session,
                rowsPadding: rowsPadding,
                height: underButtons ? context.tokens.metrics.headerHeight : null,
                buttonPadding: underButtons
                    ? EdgeInsets.symmetric(horizontal: gap * 1.25, vertical: gap / 2)
                    : null,
                trailing: [if (!underButtons) const SidebarOwnToggle()],
              ),
            ),
      child: ScreenStack<AppScreen>(
        current: screen,
        place: (s) => s.index,
        builder: (context, s) => switch (s) {
          // A phone's Notes has no drawer (internal 1179): Home holds its rows, so none here
          // (they were a second tree, built offstage for nothing).
          AppScreen.notes =>
            compact
                ? const SizedBox.shrink()
                : _notes((
                    session,
                    destination,
                  ), () => _NotesSide(session: session, destination: destination)),
          // Its search field first (SidebarSearch); so the Calendar's.
          AppScreen.todo => TodoSide(
            // A phone's sidebar makes way for the list picked.
            onPicked: () => ref.read(shellProvider.notifier).showPage(),
            end: math.max(sideListEnd(context, sidebarListGap), SidebarCorner.roomOf(context)),
          ),
          AppScreen.calendar => CalendarSide(
            // A phone's sidebar makes way for the view or the day picked.
            onPicked: () => ref.read(shellProvider.notifier).showPage(),
            end: math.max(sideListEnd(context, sidebarListGap), SidebarCorner.roomOf(context)),
          ),
        },
      ),
    );
  }
}

/// Notes' part of the sidebar: its list (a phone's too: its folders as pages and its notes as rows with
/// their first lines went back to the tree, internal 1071).
///
/// Its tree follows the page: a file opened anywhere shows its row there ([treeRevealProvider]).
class _NotesSide extends ConsumerStatefulWidget {
  const _NotesSide({required this.session, required this.destination});

  final VaultSession session;
  final Destination destination;

  @override
  ConsumerState<_NotesSide> createState() => _NotesSideState();
}

class _NotesSideState extends ConsumerState<_NotesSide> {
  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(_NotesSide old) {
    super.didUpdateWidget(old);
    if (old.destination != widget.destination || old.session != widget.session) _follow();
  }

  /// After this frame (a provider can't change while widgets build).
  void _follow() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) ref.read(treeRevealProvider.notifier).follow(widget.destination.path);
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: sidebarListGap),
            child: NotesSidebarList(canWrite: !widget.session.readOnly, destination: widget.destination),
          ),
        ),
      ],
    );
  }
}

/// Search, Home, Commands and Settings (no "new" rows: Home's tiles and the Files menu make things, internal
/// 1015), then the library's sections ([NotesLibrarySections]).
class NotesSidebarList extends ConsumerWidget {
  const NotesSidebarList({super.key, required this.canWrite, required this.destination});

  final bool canWrite;
  final Destination destination;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget row(String key, IconData icon, String label, VoidCallback onPress, {bool selected = false}) =>
        SidebarRowSlot(
          child: FSidebarItem(
            key: Key(key),
            icon: Icon(icon),
            label: Text(label),
            selected: selected,
            onPress: onPress,
          ),
        );
    // Its last row scrolls up clear of the bar of screens.
    final covered = math.max(sideListEnd(context, sidebarListGap), SidebarCorner.roomOf(context));
    final room = SliverToBoxAdapter(child: SizedBox(height: covered));
    final list = CustomScrollView(
      key: const Key('sidebar-list'),
      primary: false,
      slivers: [
        SidebarSection(
          sliver: SliverList.list(
            children: [
              row('sidebar-search', AppIcons.search, 'Search', () => openQuickSwitcher(context, ref)),
              row(
                'sidebar-home',
                AppIcons.home,
                'Home',
                () => ref.read(workspaceProvider.notifier).open(Destination.home),
                selected: destination is HomeDestination,
              ),
              row(
                'sidebar-commands',
                FLucideIcons.command,
                'Commands',
                () => openCommandPalette(context, ref),
              ),
              row('open-settings', AppIcons.settings, 'Settings', () => openAppSettings(context)),
              const SidebarUpdateRow(),
            ],
          ),
        ),
        NotesLibrarySections(canWrite: canWrite, destination: destination, covered: covered),
        room,
      ],
    );
    // The user's hand on the list: it no longer waits to show the page's row.
    final reveal = ref.read(treeRevealProvider.notifier);
    return Listener(
      onPointerDown: (_) => reveal.done(),
      onPointerSignal: (_) => reveal.done(),
      onPointerPanZoomStart: (_) => reveal.done(),
      child: LibraryDropArea(child: list),
    );
  }
}

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../canvas/canvas.dart';
import '../design/design.dart' show ShellMetrics, outsideFrame;
import '../editor/editor.dart';
import '../features/files/file_page.dart';
import '../features/home/home_page.dart';
import '../features/library/library.dart';
import '../features/search/search.dart' show pickVaultImage;
import '../features/vaults/vault_status.dart';
import '../flashcards/flashcards.dart';
import '../git_ui/note_sync_banner.dart';
import '../kanban/kanban.dart';
import '../pdf/pdf_reader.dart';
import '../services/services.dart';
import '../workspace/workspace.dart';
import 'app_commands.dart';
import 'home_new.dart';
import 'note_heading.dart';
import 'phone_home.dart';
import 'returning_scroll.dart';
import 'shell_state.dart';
import 'trash_shown.dart';

/// The page of one history entry. It owns the page's scroll controller: the entry's view
/// state places it when it is built (switching tabs, back and forward keep the place), and
/// where it was left goes back to the workspace when a scroll ends and when it goes away.
/// Keyed by the entry id, so another page always starts fresh.
class TabPage extends ConsumerStatefulWidget {
  const TabPage({super.key, required this.session, required this.tabId, required this.entry});

  final VaultSession session;

  /// The tab showing it (a note's close closes that tab, on whichever side).
  final int tabId;
  final HistoryEntry entry;

  @override
  ConsumerState<TabPage> createState() => _TabPageState();
}

class _TabPageState extends ConsumerState<TabPage> {
  late final ScrollController _scroll;
  late final WorkspaceNotifier _workspace;
  late final void Function(int entryId, EditorViewState view) _setView;

  /// Where the page was left, as last recorded.
  EditorViewState get _view => _workspace.viewOf(widget.entry);

  /// Where the page was last seen (the controller has no position once the list is gone).
  double? _offset;

  @override
  void initState() {
    super.initState();
    _workspace = ref.read(workspaceProvider.notifier);
    _scroll = ReturningScrollController(initialScrollOffset: _view.scrollOffset)
      ..addListener(() => _offset = _scroll.offset);
    _setView = _workspace.viewSetter();
  }

  /// The entry's view with the place it was left, or null when that is what it holds.
  EditorViewState? _changedView() {
    final offset = _offset;
    if (offset == null) return null;
    final view = _view;
    final place = math.max(0.0, offset);
    return place == view.scrollOffset ? null : view.copyWith(scrollOffset: place);
  }

  bool _scrollEnded(ScrollEndNotification n) {
    if (n.metrics.axis == Axis.vertical) {
      outsideFrame(() {
        if (!mounted) return;
        if (_changedView() case final view?) _setView(widget.entry.id, view);
      });
    }
    return false;
  }

  @override
  void dispose() {
    // Providers can't change while the tree is being torn down: right after.
    if (_changedView() case final view?) {
      final (setView, id) = (_setView, widget.entry.id);
      scheduleMicrotask(() => setView(id, view));
    }
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollEndNotification>(
    onNotification: _scrollEnded,
    // A canvas embedded in a note shows its board.
    child: FileEmbedBodies(builder: canvasEmbedBody, child: _page()),
  );

  Widget _page() => switch (widget.entry.destination) {
    HomeDestination() => _home(),
    NoteDestination(:final path) => Column(
      children: [
        NoteConflictBanner(path: path.value),
        Expanded(
          child: NoteView(
            path: path,
            find: ref.watch(pageFindProvider(widget.entry.id)),
            controller: _scroll,
            onClose: () => ref.read(workspaceProvider.notifier).close(widget.tabId),
            // A note opens with its name large and its line (internal 1061), on a computer as on
            // a phone (internal 1225): the page header's name too there.
            header: NoteHeading(path: path),
            faces: {
              NoteKind.deck: (document) => DeckPage(
                document: document,
                controller: _scroll,
                menu: ref.watch(pageMenuProvider(widget.entry.id)),
                back: ref.watch(pageBackProvider(widget.entry.id)),
              ),
              NoteKind.board: (document) => _belowStatusBar(BoardPage(document: document)),
            },
          ),
        ),
      ],
    ),
    CanvasDestination(:final path) => CanvasView(
      path: path,
      find: ref.watch(pageFindProvider(widget.entry.id)),
      menu: ref.watch(pageMenuProvider(widget.entry.id)),
      pickFile: (BuildContext context) => pickVaultFile(context, ref),
      pickImage: (BuildContext context) => pickVaultImage(context, ref),
      place: _view.board,
      onPlace: (place) => _setView(widget.entry.id, _view.copyWith(board: place)),
    ),
    FileDestination(:final path) => FilePage(
      path: path,
      note: ref.watch(pageNoteProvider(widget.entry.id)),
      menu: ref.watch(pageMenuProvider(widget.entry.id)),
      reader: ref.watch(pdfReaderProvider(widget.entry.id)),
      find: ref.watch(pageFindProvider(widget.entry.id)),
      place: _view.board,
      onPlace: (place) => _setView(widget.entry.id, _view.copyWith(board: place)),
      onShow: (path) => ref.read(workspaceProvider.notifier).showIn(widget.entry.id, FileDestination(path)),
      onTrash: widget.session.readOnly ? null : (path) => unawaited(trashShown(context, ref, path)),
      bare: ref.watch(pageBareProvider(widget.entry.id)),
      strip: !ref.watch(shellProvider.select((s) => s.inspectorShown)),
    ),
    TagDestination(:final tag) => TagPage(tag: tag, controller: _scroll),
    TrashDestination() => TrashPage(controller: _scroll),
  };

  /// Home; a phone's is the sidebar's page too ([PhoneHome], internal 1079).
  Widget _home() {
    final footer = VaultStatus(session: widget.session);
    if (ShellMetrics.isCompact(MediaQuery.sizeOf(context).width)) {
      return PhoneHome(
        session: widget.session,
        controller: _scroll,
        back: ref.watch(pageBackProvider(widget.entry.id)),
        footer: footer,
      );
    }
    return HomePage(controller: _scroll, footer: footer, actions: homeActions(context, ref, widget.session));
  }

  /// A page that doesn't scroll under a phone's status bar starts below it (a no-op where the
  /// page's header holds the status bar: `PageFrame`).
  static Widget _belowStatusBar(Widget page) =>
      SafeArea(left: false, right: false, bottom: false, child: page);
}

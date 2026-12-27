import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart' show AppTextStylesContext, DuoTokensContext, FoundColors, ToolbarArea;
import '../../ink/canvas_palette.dart';
import '../../ink/ink_environment.dart';
import '../../ink/ink_measure.dart';
import '../../surface/board_place.dart';
import '../../surface/board_viewport.dart';
import '../../surface/board_wheel.dart';
import '../../surface/toolbar_stand.dart';
import '../../workspace/workspace.dart' show BoardPlace, PageFind, PageMenu;
import '../cards/web_page.dart';
import '../document/canvas_document.dart';
import '../recording/audio_card.dart';
import '../recording/canvas_recordings.dart';
import '../recording/recording_bar.dart';
import 'board_actions.dart';
import 'board_corner.dart';
import 'board_drops.dart';
import 'board_editing.dart';
import 'board_find.dart';
import 'board_ink.dart';
import 'board_input.dart';
import 'board_labels.dart';
import 'board_live.dart';
import 'board_reveal.dart';
import 'board_selection.dart';
import 'board_views.dart';
import 'board_world.dart';
import 'canvas_clipboard.dart';
import 'canvas_toolbar_dock.dart';
import 'dot_grid.dart';
import 'editing_layer.dart';
import 'far_layer.dart';
import 'more_layer.dart';
import 'paper_pages.dart';
import 'paper_view.dart';
import 'selection_painter.dart';

/// The board (CANVAS.md §2–3) of an open canvas: the dot grid in screen space, then, under
/// one transform in canvas points, groups, arrows, cards and drawings, then the selection in
/// screen space and the toolbar. A pan or a zoom changes only the transform (and the
/// grid); cards are built while near the view. It opens where it was left, else at its top left
/// corner at a readable size, or all of it where that is readable ([openingView]).
///
/// Keys: ⌫ deletes the selection, ⌘Z / ⇧⌘Z undo and redo, ⌘A selects all, ↩ edits the
/// selected card, V P H E pick Select, Pen, Highlighter, Eraser, T adds a text card, G groups,
/// ⌘+ ⌘− ⌘0 zoom, esc ends editing, then selects none, then picks Select. While a card's text or
/// an arrow's label is edited the keys are its own. With a drawing tool, `InkInput` takes the
/// pointers (the Pencil, palms, fingers) and `BoardInput` only the wheel.
class CanvasBoard extends ConsumerStatefulWidget {
  const CanvasBoard({
    super.key,
    required this.document,
    required this.clipboard,
    required this.ink,
    this.pickFile,
    this.pickImage,
    this.openFile,
    this.place,
    this.onPlace,
    this.find,
    this.readNote,
    this.recordings,
    this.menu,
    this.saveFiles,
  });

  final CanvasDocument document;

  /// Cards copied on any board (`canvasClipboardProvider`).
  final CanvasClipboard clipboard;

  /// The Pencil's native data and whether a Pencil was used (`inkEnvironmentProvider`).
  final InkEnvironment ink;

  /// Picks a note or file for a note card (the quick switcher); null: no Note button.
  final Future<VaultPath?> Function(BuildContext context)? pickFile;

  /// Picks an image of the vault as a paper canvas's pages; null: no Image… paper.
  final Future<VaultPath?> Function(BuildContext context)? pickImage;

  /// Opens a file card's file in a tab (Open, or a double tap on a card that isn't edited).
  final ValueChanged<VaultPath>? openFile;

  /// Where the board was left (its tab's); null: it opens at [openingView].
  final BoardPlace? place;

  /// Told where the board is a moment after it stops moving, and when it goes away.
  final ValueChanged<BoardPlace>? onPlace;

  /// The page's find, and a note card's note to search in.
  final PageFind? find;
  final Future<String?> Function(VaultPath path)? readNote;

  /// The canvas's recordings; null: no record button, no player.
  final CanvasRecordings? recordings;

  /// The page's additions to a phone's ⋯ menu (`pageMenuProvider`): the canvas's settings.
  final PageMenu? menu;

  /// Saves files dropped from another app where the canvas's attachments go.
  final Future<ImportResult> Function(List<OutsideFile> files)? saveFiles;

  @override
  ConsumerState<CanvasBoard> createState() => CanvasBoardState();
}

class CanvasBoardState extends ConsumerState<CanvasBoard>
    with
        TickerProviderStateMixin,
        BoardActions,
        BoardLabels,
        BoardInk,
        BoardReveal,
        BoardViews,
        BoardPaper,
        BoardFind,
        BoardEditing,
        BoardDrops {
  @override
  final viewport = BoardViewport();
  @override
  final board = BoardState();
  final _focus = FocusNode(debugLabel: 'canvas board');
  @override
  FocusNode get boardFocus => _focus;
  final _pages = WebPageKeys();
  PlaceReporter? _reporter;
  bool _placed = false;
  Size _size = Size.zero;

  /// The keyboard's height at the last build: a web card's page is brought into view while it
  /// rises, not on every build after (the user's own zoom and pan stay). A text or note card's
  /// editor shows its caret itself ([BoardReveal]).
  double _keyboard = 0;

  @override
  CanvasDocument get document => widget.document;
  @override
  PageFind? get pageFind => widget.find;
  @override
  Future<String?> Function(VaultPath path)? get readNote => widget.readNote;
  @override
  TextStyle arrowLabelStyle = const TextStyle();
  @override
  TextDirection arrowLabelDirection = TextDirection.ltr;
  @override
  Size get boardSize => _size;
  @override
  CanvasClipboard get clipboard => widget.clipboard;
  @override
  Future<VaultPath?> Function(BuildContext context)? get pickFile => widget.pickFile;
  @override
  Future<VaultPath?> Function(BuildContext context)? get pickImage => widget.pickImage;
  @override
  ValueChanged<VaultPath>? get openFile => widget.openFile;
  @override
  CanvasRecordings? get recordings => widget.recordings;
  @override
  PageMenu? get pageMenu => widget.menu;
  @override
  Future<ImportResult> Function(List<OutsideFile> files)? get saveFiles => widget.saveFiles;

  @override
  void initState() {
    super.initState();
    document.addListener(documentChanged);
    attachPaper();
    _measureInk();
    if (widget.onPlace case final report?) _reporter = PlaceReporter(viewport, () => _size, report);
    // After the first frame: the find may answer the bar at once, which is built elsewhere.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) attachFind(null);
    });
  }

  @override
  void didUpdateWidget(CanvasBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.document != widget.document) {
      oldWidget.document.removeListener(documentChanged);
      widget.document.addListener(documentChanged);
      _measureInk();
    }
    if (oldWidget.find != widget.find) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) attachFind(oldWidget.find);
      });
    }
  }

  @override
  void dispose() {
    document.removeListener(documentChanged);
    detachFind();
    _reporter?.dispose();
    glide.dispose();
    viewport.dispose();
    board.dispose();
    _focus.dispose();
    labelField?.dispose();
    liveInk.dispose();
    super.dispose();
  }

  /// On paper the pens are as wide as real ones.
  void _measureInk() => board.measure = document.doc?.paper == null ? InkMeasure.points : InkMeasure.paper;

  /// An undo or a change from elsewhere may take selected nodes away.
  void documentChanged() {
    _measureInk();
    if (document.doc case final doc?) board.selection = board.selection.on(doc);
    findDocumentChanged();
    settlePaper();
  }

  void _place(Size size) {
    if (_placed || size.isEmpty) return;
    _placed = true;
    if (document.doc?.paper case final paper?) return placePaper(paper, size, widget.place);
    if (widget.place case final place?) return showPlace(viewport, place, size, notify: false);
    final doc = document.doc, view = doc == null ? null : openingView(doc, size, fitRoom);
    viewport.set(view?.scale ?? 1, view?.offset ?? size.center(Offset.zero), notify: false);
  }

  @override
  InkEnvironment get inkEnvironment => widget.ink;

  /// A pointer went down on the board: it takes the keyboard (unless a card is edited).
  @override
  void pressed() {
    if (board.editing == null && board.labelEditing == null) _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    arrowLabelStyle = DefaultTextStyle.of(context).style.merge(context.text.sm);
    arrowLabelDirection = Directionality.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom, stand = ToolbarStand.of(context, ref);
    final bar = stand.isPhone ? stand.phoneRoom(context) : EdgeInsets.zero;
    if (board.editing != null && keyboard > _keyboard) {
      WidgetsBinding.instance.addPostFrameCallback((_) => revealPage());
    }
    _keyboard = keyboard;
    return ListenableBuilder(
      listenable: board,
      builder: (context, child) => CallbackShortcuts(bindings: commands.keys, child: child!),
      child: Focus(
        focusNode: _focus,
        // The toolbar of a card being edited is across the board, not in the card.
        child: ToolbarArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = _size = constraints.biggest;
              paperRoom(context, size, bar: bar);
              measureRoom(context, stand);
              _place(size);
              return Stack(
                fit: StackFit.expand,
                children: [
                  // A paper canvas's pages in their tone's theme (CANVAS.md §4 "Paper").
                  PaperScope(
                    changes: document,
                    doc: () => document.doc,
                    builder: (context, look) => dropArea(_layers(context, size, look)),
                  ),
                  if (widget.recordings case final recordings?)
                    Positioned.fill(child: RecordingBar(recordings: recordings)),
                  Positioned.fill(
                    child: BoardCorner(
                      document: document,
                      board: board,
                      viewport: viewport,
                      size: size,
                      onWhole: commands.zoomToFit,
                      onSpot: showSpot,
                      onZoom: commands.zoomBy,
                      recordings: widget.recordings,
                    ),
                  ),
                  Positioned.fill(child: CanvasToolbarDock(actions: this)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// A tap on a card's More shows all its text, on its Less no more than fits. One on an audio card's play button plays or pauses it; on the writing of the recording
  /// open in the player, jumps there and plays (CANVAS.md §4 "Recordings").
  bool _tapAt(CanvasPoint at, {required bool precise}) {
    final on = viewport.toScreen(Offset(at.x, at.y));
    if (moreAt(document, board, viewport, on, slop: precise ? 2 : 8) case final id?) {
      board.overflow.toggle(id);
      return true;
    }
    final recordings = widget.recordings, doc = document.doc;
    if (recordings == null || doc == null) return false;
    final scale = viewport.scale;
    final play = FarView.at(scale) == 1
        ? null
        : audioButtonAt(doc, at, scale, slop: (precise ? 2 : 8) / scale);
    if (play case final id?) {
      unawaited(recordings.openRecording == id ? recordings.toggle() : recordings.play(id));
      return true;
    }
    final open = recordings.openRecording;
    if (open == null) return false;
    final ms = recordedTimeAt(doc, open, at, tolerance: (precise ? 4 : 12) / scale);
    if (ms == null) return false;
    unawaited(recordings.seek(ms).then((_) => recordings.isPlaying ? null : recordings.play(open)));
    return true;
  }

  /// The board under the toolbar: the input, the background, the world under the viewport's
  /// transform, the card being edited, the live ink, what is found and the selection.
  Widget _layers(BuildContext context, Size size, BoardLook look) {
    final palette = CanvasPalette.of(context, board: look.paper?.page);
    return Listener(
      // A touch on the board, with any tool, closes the pen's panel.
      onPointerDown: (_) => board.styling = null,
      child: ListenableBuilder(
        listenable: board,
        builder: (_, child) => BoardWheel(
          viewport: viewport,
          leaves: (local) => layerTakes(document.doc, board, viewport, local),
          child: inkInput(
            palette,
            BoardInput(
              enabled: !board.tool.isDrawing,
              viewport: viewport,
              document: document,
              board: board,
              size: size,
              onPressed: pressed,
              onDoubleTap: doubleTapped,
              onTapWhileEditing: endEditing,
              onPull: pulled,
              onMenu: showBoardMenu,
              onOpen: (id) {
                if (document.doc?.node(id) case final node?) open(node);
              },
              onTapAt: _tapAt,
              child: child!,
            ),
          ),
        ),
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (look.paper == null && look.grid != BoardGrid.none)
                CustomPaint(painter: DotGrid(viewport, palette.gridDot, lines: look.grid == BoardGrid.lines)),
              AnimatedBuilder(
                animation: viewport,
                builder: (_, child) => Transform(transform: viewport.transform, child: child),
                child: IgnorePointer(
                  child: ListenableBuilder(
                    listenable: Listenable.merge([document, board, board.overflow]),
                    builder: (_, _) => Stack(
                      fit: StackFit.expand,
                      clipBehavior: Clip.none,
                      children: [
                        if ((look.paper, document.doc?.paper) case (final l?, final p?))
                          PaperPages(paper: p, look: l, viewport: viewport, size: size),
                        BoardWorld(
                          doc: document.doc ?? CanvasDoc(),
                          viewport: viewport,
                          size: size,
                          palette: palette,
                          pages: _pages,
                          hidden: (scale) => liveCard(document.doc, board, scale),
                          opens: true,
                          recordings: widget.recordings,
                          overflow: board.overflow,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // A card's editor shows its caret: the board glides.
              RevealHost(
                onReveal: reveal,
                child: EditingLayer(
                  document: document,
                  board: board,
                  viewport: viewport,
                  palette: palette,
                  label: () => labelField,
                  pages: _pages,
                  onDone: endEditing,
                  onOpen: open,
                  onEdit: (id) {
                    if (board.editing != id) edit(id);
                  },
                ),
              ),
              livePainter(palette),
              if (widget.find != null)
                IgnorePointer(
                  child: CustomPaint(
                    painter: FoundRings(
                      found: found,
                      viewport: viewport,
                      rectOf: matchRect,
                      filled: fillsMatch,
                      color: FoundColors.other,
                      currentColor: FoundColors.shown,
                      pop: foundPop.value,
                      corner: context.tokens.cornerAt(10),
                    ),
                  ),
                ),
              MoreLayer(document: document, board: board, viewport: viewport, palette: palette),
              IgnorePointer(
                child: CustomPaint(
                  painter: SelectionPainter(
                    viewport: viewport,
                    board: board,
                    document: document,
                    palette: palette,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

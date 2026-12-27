import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../workspace/page_find.dart';
import '../document/text_buffer.dart';
import '../editor_scope.dart';
import '../model/editor_doc.dart';
import '../model/keyboard_rules.dart';
import '../model/note_mode.dart';
import '../model/table_input.dart' show CellKey;
import '../model/text_sel.dart';
import 'block_line.dart';
import 'block_sliver.dart';
import 'editor_actions.dart';
import 'editor_attachments.dart';
import 'editor_bar.dart';
import 'editor_block_actions.dart';
import 'editor_controller.dart';
import 'editor_find.dart';
import 'editor_gestures.dart';
import 'editor_hover.dart';
import 'editor_links.dart';
import 'editor_page.dart';
import 'editor_sight.dart';
import 'editor_styles.dart';
import 'editor_suggestions.dart';
import 'editor_undo.dart';
import 'floating_cursor.dart';
import 'ime_bridge.dart';
import 'incoming_tint.dart';
import 'link_host.dart';
import 'missing_links.dart';
import 'note_strip.dart';
import 'rich_blocks.dart';
import 'selection_chrome.dart';
import 'table_view.dart';
import 'task_chips.dart' show dayToday;
import 'toolbar_layer.dart';

/// The note editor (internal EDITOR): one text, one keyboard connection, blocks drawn lazily by
/// Flutter. Edits go through [TextBuffer], which saves them and keeps the undo history; the
/// page scrolls with [controller] (the tab's, so it keeps the place).
class NoteEditor extends StatefulWidget {
  const NoteEditor({
    super.key,
    required this.document,
    required this.controller,
    this.links,
    this.pageWidth = ShellMetrics.pageWidth,
    this.mode = NoteMode.livePreview,
    this.compact = false,
    this.find,
    this.header,
  });

  final TextBuffer document;
  final ScrollController controller;

  /// Opens and previews the note's links; without it a tap on a link places the caret.
  final LinkHost? links;

  /// The widest the text column gets.
  final double pageWidth;

  /// Source shows every block as written; reading can't be edited and shows none so.
  final NoteMode mode;

  /// A canvas card's text: thin margins, no room below the last line.
  final bool compact;

  /// The page's find (its bar under the header): its matches are painted, the one shown
  /// brought into view.
  final PageFind? find;

  /// What the page shows before the note's blocks ([EditorPage.header]).
  final Widget? header;

  @override
  State<NoteEditor> createState() => NoteEditorState();
}

class NoteEditorState extends State<NoteEditor>
    with
        TickerProviderStateMixin,
        EditorLinks,
        RichBlocks,
        EditorAttachments,
        EditorSuggestions,
        EditorBlockActions,
        EditorFind,
        MissingLinks,
        EditorHover
    implements EditorView, LineHost, ImeHost, FloatingHost, GestureHost, ChromeHost, ToolbarHost {
  late final ImeBridge ime = ImeBridge(this);

  /// The note's editing: what the keys, the toolbar and the menus do to it.
  @override
  late final EditorController commands = EditorController(this);
  final _focus = FocusNode(debugLabel: 'note editor');
  final _caretVisible = ValueNotifier(true);
  final _overlay = OverlayPortalController();
  late final _floating = FloatingCursor(this);
  late final _incoming = incomingTintController(this);
  late final _tint = incomingTintOf(_incoming);
  int _seenIncoming = 0; // the arrivals already tinted (set in initState)

  /// Where the blocks are on the screen, and what scrolls into view.
  late final _sight = EditorSight(this, doc: () => doc, scroll: () => _scroll);
  late final _undo = EditorUndo(document, edited);
  @override
  late final SelectionChrome chrome = SelectionChrome(this);

  /// The toolbar: what it shows and does, wherever it is drawn.
  @override
  late final EditorBar bar = EditorBar(
    this,
    hideKeyboard: ime.detach,
    showKeyboard: () {
      if (hasFocus && _editable) ime.attach();
    },
  );
  late final AppLifecycleListener _lifecycle;
  late EditorStyles _styles;
  DuoTokens? _tokens; // what they are from
  Timer? _blink;

  /// How often the caret was put somewhere: it glides there from where it was (`EditorCaret.moves`).
  int _caretMoves = 0;

  /// The block the last edit left the caret in, until it leaves it (`BlockSpacing.written`).
  int? _written;
  double _lastInsets = 0;

  /// Whether the note was on the focused side of two at the last look ([ActiveSide]).
  bool _activeSide = true;

  /// A keyboard change is being applied: the keyboard already has it (no echo back).
  bool _fromKeyboard = false;

  static const _blinkPeriod = Duration(milliseconds: 530);

  @override
  TextBuffer get document => widget.document;
  @override
  EditorDoc get doc => widget.document.doc;
  ScrollController get _scroll => widget.controller;
  bool get _editable => document.canEdit && widget.mode != NoteMode.reading;

  @override
  void initState() {
    super.initState();
    document.addListener(_documentChanged);
    _seenIncoming = document.incomingId;
    _focus.addListener(_focusChanged);
    _gridPolicy();
    watchLinks();
    bar
      ..sync()
      ..swap.addListener(_barOpened)
      ..door.addListener(_barOpened);
    _lifecycle = AppLifecycleListener(onStateChange: _appStateChanged);
    // The floating caret and the handles live in the overlay, outside the editor's gestures.
    _afterLayout(_overlay.show);
    _takeReveal();
    // After the first frame: the find may answer the bar at once, which is built elsewhere.
    _afterLayout(() => attachFind(null));
  }

  @override
  void didUpdateWidget(NoteEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.document != widget.document) {
      oldWidget.document.removeListener(_documentChanged);
      widget.document.addListener(_documentChanged);
      _seenIncoming = widget.document.incomingId;
      _undo.document = widget.document;
      watchLinks();
      ime.sync();
      _undo.sync();
      bar.noteChanged();
    }
    if (oldWidget.mode != widget.mode) bar.sync();
    if (widget.mode == NoteMode.reading && oldWidget.mode != NoteMode.reading) _focus.unfocus();
    if (oldWidget.mode != widget.mode || oldWidget.document != widget.document) _gridPolicy();
    if (oldWidget.find != widget.find) _afterLayout(() => attachFind(oldWidget.find));
  }

  @override
  void dispose() {
    document.removeListener(_documentChanged);
    detachFind();
    unawaited(document.flush());
    _lifecycle.dispose();
    _blink?.cancel();
    _floating.dispose();
    _incoming.dispose();
    _sight.dispose();
    if (_last?.value == bar) _last?.value = null;
    bar.dispose();
    chrome.dispose();
    _undo.detach();
    ime.detach();
    _focus.dispose();
    _caretVisible.dispose();
    super.dispose();
  }

  void _documentChanged() {
    if (!mounted) return;
    if (!_fromKeyboard) ime.sync();
    _undo.sync();
    _takeReveal();
    leaveLink();
    linksMayHaveChanged();
    findDocumentChanged();
    if (document.incomingId != _seenIncoming) {
      _seenIncoming = document.incomingId;
      _incoming.forward(from: 0);
    }
    rawTableLeft();
    bar.sync();
    setState(() {});
  }

  /// Grid tables' cells take the caret as text (internal EDITOR §6) except in source mode, where a
  /// table is its Markdown. The note's state is shared by its editors: the focused one sets it.
  void _gridPolicy() {
    final grid = widget.mode != NoteMode.source;
    if (doc.gridTables == grid) return;
    doc.gridTables = grid;
    doc.select(doc.selection); // the caret out of the pipes (or free in them)
    _afterLayout(findDocumentChanged); // addresses are found only where they show
  }

  /// Brings the block [TextBuffer.reveal] asked for to the top (asked before the editor
  /// was built, too: a backlink opening its note).
  void _takeReveal() {
    if (document.takeReveal() case final at?) {
      commands.forgetGoal();
      _afterLayout(() => _sight.jumpTo(at, alignment: 0.05));
    }
  }

  /// Leaving the app saves at once (iOS may end it in the background).
  void _appStateChanged(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(document.flush());
  }

  // MARK: LineHost

  @override
  EditorStyles get styles => _styles;

  /// The same object as long as the theme is the same: the lines compare it.
  void _takeStyles(BuildContext context) {
    final tokens = context.tokens;
    if (identical(tokens, _tokens)) return;
    _tokens = tokens;
    _styles = EditorStyles.of(context);
  }

  @override
  Object get look => (_styles, _editable, widget.links, missingLinks, dayToday());

  @override
  EditorBlock blockNow(EditorBlock drawn) {
    final i = doc.indexOf(drawn.id);
    // A line whose block changed keeps its own until it is built again, with the text it shows.
    return i >= 0 && doc.blocks[i].block == drawn.block ? doc.blocks[i] : drawn;
  }

  @override
  ValueListenable<bool> get caretVisible => _caretVisible;
  @override
  void register(int id, BlockLineState state) => _sight.register(id, state);
  @override
  void unregister(int id, BlockLineState state) => _sight.unregister(id, state);

  @override
  BlockLineState? line(int id) => _sight.line(id);

  @override
  void laidOut(int id, double width, double height) => document.extents.record(id, width, height);

  @override
  bool get canEdit => _editable;

  // MARK: Focus, caret, selection

  /// Whether the note itself is being edited: its own node has the focus. A field inside it
  /// (a table's cell) takes the focus from it, and with it the caret and the keys (two
  /// carets, Backspace in both).
  @override
  bool get hasFocus => _focus.hasPrimaryFocus;

  void _focusChanged() {
    if (hasFocus) {
      ActiveSide.activate(context); // typing here makes its side the focused one
      (_last = EditorScope.lastOf(context))?.value = bar;
      if (_editable) {
        ime.attach();
        _undo.attach();
      }
      restartBlink();
      _gridPolicy();
      bar.sync();
      if (widget.compact) _afterLayout(_reveal); // a card: its board shows the caret
    } else {
      ime.detach();
      if (!bar.menuOpen) bar.left();
      _undo.detach();
      chrome.hideMenu();
      chrome.hideMagnifier();
      _blink?.cancel();
      _written = null;
    }
    setState(() {});
  }

  /// Where the window keeps the editor typed in last.
  ValueNotifier<EditorBar?>? _last;

  @override
  void focus() {
    if (!hasFocus) return _focus.requestFocus();
    if (bar.swap.open) return bar.swap.hide(); // the keyboard back in its place
    if (_editable) ime.attach(); // shows the keyboard again if it was dismissed
  }

  /// The Insert panel came or went: the caret stays clear of it.
  void _barOpened() {
    if (!mounted) return;
    setState(() {});
    if (bar.swap.open) _afterLayout(_reveal);
  }

  /// Escape closes the Insert panel or a page of a phone's toolbar (a hardware keyboard), before the suggestions'
  /// keys.
  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (ime.wantsKeys) return KeyEventResult.skipRemainingHandlers;
    if (bar.walk.key(event)) return KeyEventResult.handled;
    final open = bar.swap.open || bar.door.value != null;
    if (open && event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
      bar
        ..closeDoor()
        ..swap.hide();
      return KeyEventResult.handled;
    }
    // Windows' and Linux's menu key, and ⇧F10: what a right click at the caret opens.
    if (usesCtrlKeys(defaultTargetPlatform) &&
        event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.contextMenu ||
            event.logicalKey == LogicalKeyboardKey.f10 && HardwareKeyboard.instance.isShiftPressed)) {
      if (caretRect(doc.selection.head) case final caret?) showBlockActions(caret, words: true);
      return KeyEventResult.handled;
    }
    return suggestionKey(node, event);
  }

  @override
  void restartBlink() {
    _caretMoves++;
    _blink?.cancel();
    _caretVisible.value = true;
    _blink = Timer.periodic(_blinkPeriod, (_) => _caretVisible.value = !_caretVisible.value);
  }

  /// Moves the selection. [pin]: keep the caret's new block where it is on screen while the
  /// old one changes look (taps). [reveal]: scroll the caret into view (keyboard motion).
  @override
  void select(TextSel selection, {bool pin = false, bool keepGoal = false, bool reveal = true}) {
    final oldBlock = doc.blockAt(doc.selection.head).id;
    if (!keepGoal) commands.forgetGoal();
    document.select(selection);
    final newBlock = doc.blockAt(doc.selection.head);
    if (newBlock.id != _written) _written = null;
    if (pin && newBlock.id != oldBlock) _sight.pin(newBlock.id);
    restartBlink();
    if (reveal) _afterLayout(_reveal);
  }

  @override
  void edited() {
    _written = doc.blockAt(doc.selection.head).id;
    commands.forgetGoal();
    restartBlink();
    _afterLayout(_reveal);
  }

  void _afterLayout(VoidCallback f) => SchedulerBinding.instance.addPostFrameCallback((_) {
    if (mounted) f();
  });

  @override
  Rect? caretRect(int offset) => _sight.lineAt(offset)?.caretRect(offset);

  @override
  (int, int)? laidLine(int offset) => _sight.lineAt(offset)?.laidLine(offset);

  @override
  bool scrollPage(bool forward, {bool smooth = false}) => _sight.page(
    forward,
    covered: widget.compact ? 0 : _keyboardCover,
    smooth: smooth && context.motion(Motion.light) > Duration.zero,
  );

  @override
  void scrollToEdge(bool forward) => _sight.toEdge(forward);

  @override
  void afterLayout(VoidCallback f) => _afterLayout(f);

  @override
  Rect? localCaretRect(int offset) => _sight.lineAt(offset)?.localCaretRect(offset);

  @override
  TableViewState? tableView(int id) => _sight.line(id)?.table;

  @override
  Rect? blockBounds(int id) => _sight.bounds(id);

  @override
  bool keyboardCovers(TextSel selection) => ime.covers(selection);

  @override
  void autoScroll(Offset point, VoidCallback onTick) => _sight.autoScroll(point, onTick);

  @override
  void stopAutoScroll() => _sight.stopAutoScroll();

  @override
  RenderBox? get viewport => _sight.viewport;

  void _reveal() {
    final box = viewport;
    if (box == null || !_scroll.hasClients) return;
    final head = doc.selection.head, caret = caretRect(head), before = _scroll.position.pixels;
    // A card on a canvas: its board keeps the caret above the keyboard (below).
    _sight.reveal(head, margin: _revealMargin, bottomInset: widget.compact ? 0 : _keyboardCover);
    if (widget.compact && caret != null) {
      final caretNow = caret.translate(0, before - _scroll.position.pixels);
      // The board knows the keyboard, not the Insert panel: its room is asked for under the caret.
      final panel = _editing ? _keyboardCover - toolbarCover(context) : 0.0;
      showCaretAround(
        box,
        Rect.fromLTRB(caretNow.left, caretNow.top, caretNow.right, caretNow.bottom + panel),
      );
    }
  }

  // MARK: EditorFind

  @override
  PageFind? get pageFind => widget.find;

  @override
  int? get firstVisibleBlock => _sight.firstVisible;

  /// A match shown: in the middle of what the bars and the keyboard leave of the page (a block far off is
  /// jumped to first).
  @override
  void revealFound(int start, int end) => _afterLayout(() {
    bool centre(Duration over) => _sight.centre(
      start,
      top: MediaQuery.paddingOf(context).top,
      bottom: math.max(_keyboardCover, MediaQuery.paddingOf(context).bottom),
      over: over,
    );
    if (centre(context.glide)) return;
    _sight.jumpTo(start);
    _afterLayout(() => centre(Duration.zero));
  });

  /// How far from the page's edges the caret is kept.
  double get _revealMargin => _styles.gap * 3.5;

  /// Whether the note is being edited (one of the toolbar's menus may have the focus).
  bool get _editing => (hasFocus || bar.menuOpen) && _editable;

  /// Whether the toolbar is over the page: as long as the note can be edited, so the text stays where
  /// it is as the caret comes and goes.
  bool get _stripShown =>
      !widget.compact && _editable && NoteStrip.fits(context) && EditorScope.showsToolbar(context);

  /// The keyboard's height and its toolbar's, over the bottom of the screen.
  double get _keyboardCover =>
      _editing ? toolbarCover(context, panel: bar.swap.height) : MediaQuery.viewInsetsOf(context).bottom;

  void _reportGeometry() {
    final box = viewport;
    if (box == null || !ime.attached || !box.hasSize) return;
    final toGlobal = box.getTransformTo(null);
    final toLocal = Matrix4.tryInvert(toGlobal);
    if (toLocal == null) return;
    final caret = caretRect(doc.selection.head);
    ime.geometry(
      size: box.size,
      transform: toGlobal,
      caret: caret == null ? null : MatrixUtils.transformRect(toLocal, caret),
    );
  }

  /// The note offset under a global point (the nearest block on screen).
  @override
  int? offsetAtGlobal(Offset global) => _sight.offsetAt(global);

  @override
  Iterable<BlockLineState> get lineViews => _sight.lines;

  // MARK: GestureHost

  @override
  double get slop => _styles.gap * 3;

  @override
  int? taskAt(Offset global) => _sight.taskAt(global);

  // MARK: ImeHost

  @override
  bool keyboardChange(int from, int to, String insert, TextSel after, {required bool composing}) {
    if (!_editable) return true;
    bar.swap.hide(); // typed on a hardware keyboard with the panel up
    if (suggestionReturn(from, to, insert)) return true;
    // Return in a grid table's cell: the cell below, a new row past the last (internal EDITOR §6).
    if (insert == '\n' && !composing && commands.caretTable != null) {
      commands.cellCommand(CellKey.down);
      chrome.hideMenu();
      return true;
    }
    final plain = DocEdit(from, to, insert, after);
    final ruled = keyboardEdit(doc, document.engine, from, to, insert, after, composing: composing);
    // In a grid table: kept in its cells; refused (Backspace at a cell's start), the keyboard
    // gets the note back.
    final edit = commands.guarded(ruled, plain, composing: composing);
    if (edit == null) return true;
    // A keystroke a rule rewrote (a list continued, a pair closed) is an undo step of its own;
    // one a table kept in its cell (a pipe escaped) goes on with the typing.
    final asTyped = edit.from == from && edit.to == to && edit.insert == insert;
    _fromKeyboard = true;
    try {
      document.apply(edit, typing: ruled == plain);
    } finally {
      _fromKeyboard = false;
    }
    chrome.hideMenu();
    edited();
    return !asTyped || doc.selection != after;
  }

  @override
  void keyboardSelection(TextSel selection) {
    _fromKeyboard = true;
    try {
      select(selection);
    } finally {
      _fromKeyboard = false;
    }
  }

  @override
  void floatingCursor(RawFloatingCursorPoint point) =>
      _floating.update(point, sidePadding: _styles.sidePadding);

  @override
  void floatingChanged() => setState(() {});

  @override
  void performSelector(String selector) {
    final intent = intentForMacOSSelector(selector);
    final context = _focus.context;
    if (intent != null && context != null) Actions.maybeInvoke(context, intent);
  }

  @override
  void keyboardClosed() => _focus.unfocus();

  @override
  Brightness get keyboardAppearance => EditorStyles.of(context).brightness;

  // MARK: Building

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Its side no longer the focused one: the keyboard goes to the side the user picked.
    final active = ActiveSide.of(context);
    if (_activeSide && !active && _focus.hasFocus) _focus.unfocus();
    _activeSide = active;
    ime.appearanceChanged();
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    if (insets != _lastInsets) {
      _lastInsets = insets;
      if (hasFocus) _afterLayout(_reveal);
    }
    final screen = MediaQuery.sizeOf(context).height;
    if (bar.swap.height > 0) _afterLayout(() => bar.swap.keyboardIs(insets, screen: screen));
    // Unfolded or widened: the strip on top has menus instead.
    bar.paged = !NoteStrip.fits(context);
    if (!bar.paged && (bar.swap.open || bar.door.value != null)) {
      _afterLayout(() {
        bar
          ..closeDoor()
          ..swap.hide();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    _takeStyles(context);
    _sight.keepPlace(
      header: widget.header != null,
      inset: widget.compact || _stripShown ? 0.0 : MediaQuery.paddingOf(context).top,
      width: MediaQuery.sizeOf(context).width,
    );
    updateSuggestions();
    if (hasFocus) {
      _afterLayout(() {
        _reportGeometry();
        if (chrome.measure() | measureSuggestions()) setState(() {});
      });
    }
    final page = DefaultTextStyle(
      style: _styles.body,
      child: OverlayPortal(
        controller: _overlay,
        overlayChildBuilder: (context) => Stack(
          children: [
            ...chrome.handles(context),
            ?suggestionPopover(context),
            ?linkPeek(context),
            ?_floating.build(context, _styles),
          ],
        ),
        child: EditorActions(
          commands: commands,
          child: Focus(
            focusNode: _focus,
            onKeyEvent: _key,
            child: ToolbarLayer(
              visible: _editing,
              card: widget.compact,
              bar: bar,
              child: attachmentDropTarget(
                EditorGestures(
                  host: this,
                  child: hoverArea(
                    EditorPage(
                      scrollKey: _sight.scrollKey,
                      controller: _scroll,
                      anchor: _sight.anchor,
                      sliverKey: _sight.sliverKey,
                      styles: _styles,
                      pageWidth: widget.pageWidth,
                      compact: widget.compact,
                      // The last lines rise above the keyboard as far as the reveal keeps the
                      // caret from it (a card on a canvas moves itself instead).
                      keyboardRoom: widget.compact ? 0 : _keyboardCover + _revealMargin,
                      onScroll: (n) {
                        pageScrolled();
                        return chrome.onScroll(n);
                      },
                      header: widget.header,
                      sliver: BlockSliver(
                        document: document,
                        list: _sight.list,
                        host: this,
                        focused: hasFocus && widget.mode != NoteMode.reading,
                        source: widget.mode == NoteMode.source,
                        tint: _tint,
                        found: widget.find == null ? null : blockFound,
                        ghostCaret: _floating.active,
                        caretMoves: _caretMoves,
                        written: _written,
                        composing: ime.composingRange,
                        startLink: chrome.startLink,
                        endLink: chrome.endLink,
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
    if (widget.compact) return page; // a card's is over its board (ToolbarLayer)
    final strip = _stripShown;
    // Always the column: the page keeps its state as the toolbar comes and goes over it.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        strip ? _strip(MediaQuery.paddingOf(context).top) : const SizedBox.shrink(),
        Expanded(
          child: MediaQuery.removePadding(context: context, removeTop: strip, child: page),
        ),
      ],
    );
  }

  /// Made once: it listens to [bar] itself, and typing builds it only where it changes.
  Widget _strip(double top) => _madeStrip((bar, top), () => NoteStrip(bar: bar, top: top));
  final _madeStrip = MadeOnce();
}

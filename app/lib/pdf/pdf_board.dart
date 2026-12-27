import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:json_canvas/json_canvas.dart';

import '../design/design.dart';
import '../design/save_problem_banner.dart';
import '../ink/canvas_palette.dart';
import '../ink/ink_environment.dart';
import '../ink/ink_input.dart';
import '../ink/ink_tool.dart';
import '../ink/live_ink.dart';
import '../surface/board_place.dart';
import '../surface/board_wheel.dart';
import '../surface/desk.dart';
import '../surface/paper_limits.dart' show paperEdge, paperPadding;
import '../surface/toolbar_position_menu.dart';
import '../surface/toolbar_stand.dart';
import '../workspace/workspace.dart' show BoardPlace, FoundPop, PageFind, PageMenu, PageNote;
import 'pdf_controls.dart';
import 'pdf_document.dart';
import 'pdf_encryption_question.dart';
import 'pdf_find.dart';
import 'pdf_gestures.dart';
import 'pdf_keys.dart';
import 'pdf_layout.dart';
import 'pdf_moves.dart';
import 'pdf_painter.dart';
import 'pdf_reader.dart';
import 'pdf_strip.dart';
import 'pdf_tiles.dart';
import 'pdf_tools.dart';

/// An open PDF's view: the pages, the ink input, what floats over them ([PdfControls]), a phone's page
/// number by its name.
class PdfBoard extends ConsumerStatefulWidget {
  const PdfBoard({
    super.key,
    required this.document,
    this.note,
    this.menu,
    this.reader,
    this.find,
    this.place,
    this.onPlace,
    this.page = 0,
    this.onPage,
    this.bare,
    this.onShare,
  });

  final PdfDocument document;
  final PageNote? note;

  /// The page's additions to a phone's ⋯: where the pen's tools stand.
  final PageMenu? menu;
  final PdfReader? reader;
  final PageFind? find;
  final BoardPlace? place;
  final ValueChanged<BoardPlace>? onPlace;

  /// The page it opens at without a [place], and told the page it is left on.
  final int page;
  final ValueChanged<int>? onPage;

  /// A phone's: the pages alone (a tap on them), and the file shared.
  final ValueNotifier<bool>? bare;
  final ValueChanged<Rect>? onShare;

  @override
  ConsumerState<PdfBoard> createState() => _PdfBoardState();
}

class _PdfBoardState extends ConsumerState<PdfBoard> with TickerProviderStateMixin, PdfMoves {
  PdfDocument get document => widget.document;

  final tools = PdfTools();
  late final tiles = PdfTiles(document);
  final pictures = PdfInkPictures();
  final live = LiveInk();
  final _focus = FocusNode(debugLabel: 'pdf');
  final _page = ValueNotifier<int>(0);
  late PdfLayout _layout = PdfLayout(document.sizes);
  late int _generation = document.generation;
  late final _eraser = PdfEraser(() => document, () => _layout, () => tools.eraser);
  late final _lasso = PdfLasso(() => document, () => _layout, tools);
  late final _found = PdfFind(document: document, pageNow: () => pageNow, onShow: _showFound);
  late final _pop = FoundPop(this);
  PlaceReporter? _reporter;
  int _jumps = 0; // the last one gone to

  double _pixelRatio = 2;
  bool _wanting = false;

  /// Wider than a phone's page.
  bool _wide = true;

  /// What the small pages need of the desk beside the page.
  double _stripRoom = 0;

  /// What the tools take of the view, scrolled clear of them.
  EdgeInsets _toolsRoom = EdgeInsets.zero;

  /// What the keyboard and a phone's find bar cover of the view while find is open.
  double _findCover = 0;

  /// Where a page scrolled to its end stops: clear of the bars, the tools and the keyboard.
  EdgeInsets get _freeRoom {
    final free = tools.writing ? room + _toolsRoom : room;
    return free.copyWith(bottom: math.max(free.bottom, _findCover));
  }

  /// The match shown comes to the middle, and grows a little.
  void _showFound(PdfMatch match) {
    _pop.play(still: context.reduceMotion);
    showMatch(match, _freeRoom);
  }

  /// The keyboard or the find bar went: the pages come back to where they may stop.
  void _coverFor(double cover) {
    if (cover == _findCover) return;
    final less = cover < _findCover;
    _findCover = cover;
    if (!less) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !viewSize.isEmpty) showView(viewport.limited(viewport.scale, viewport.offset));
    });
  }

  @override
  PdfLayout get layout => _layout;
  @override
  int get pageNow => _page.value.clamp(0, math.max(0, _layout.count - 1));

  /// The palette of the white page: new strokes' colors.
  CanvasPalette? _palette;

  @override
  void initState() {
    super.initState();
    viewport
      ..limits = PdfLimits(() => (layout: _layout, size: viewSize, room: _freeRoom))
      ..addListener(_viewChanged);
    document.addListener(_documentChanged);
    _page.addListener(_sayPage);
    _reporter = PlaceReporter(viewport, () => viewSize, _left);
    _jumps = widget.reader?.jumps ?? 0;
    widget.reader?.addListener(_asked);
    // After the first frame: the find may answer the bar at once, which is built elsewhere.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _found.attach(widget.find);
      if (ActiveSide.of(context)) _takeKeys();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _wide = PhoneToolbarPlace.of(context) == null;
    _sayPage();
  }

  /// Its keys turn the pages without a click on it first, when nothing else has the keyboard
  /// (the window's own node does then, around this one).
  void _takeKeys() {
    final now = FocusManager.instance.primaryFocus;
    if (now != null && _focus.ancestors.contains(now)) _focus.requestFocus();
  }

  @override
  void didUpdateWidget(PdfBoard old) {
    super.didUpdateWidget(old);
    if (old.reader != widget.reader) {
      old.reader?.removeListener(_asked);
      widget.reader?.addListener(_asked);
      _jumps = widget.reader?.jumps ?? 0;
    }
    if (old.find != widget.find) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _found.attach(widget.find);
      });
    }
  }

  /// Where it was left: its tab's place, and the page for the next time it is opened.
  void _left(BoardPlace place) {
    widget.onPlace?.call(place);
    if (_layout.count > 0) widget.onPage?.call(_layout.pageAt(place.y));
  }

  /// The strip or the side panel asked for a page.
  void _asked() {
    final reader = widget.reader;
    if (reader == null || reader.jumps == _jumps) return;
    _jumps = reader.jumps;
    goToPage(reader.page, top: reader.top);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _takeKeys();
    });
  }

  /// "3 of 120" by a phone's page's name (a wider one has it in the corner); "Read Only" when the PDF can't
  /// be written on.
  void _sayPage() {
    // On its way to a page asked for, the pages passed aren't said to the ones who asked.
    if (!glide.moving) widget.reader?.show(pageNow);
    final words = [if (!_wide) '${pageNow + 1} of ${document.pageCount}', if (!document.canEdit) 'Read Only'];
    widget.note?.say(this, words.isEmpty ? null : words.join(' · '));
  }

  void _write() {
    unawaited(context.theme.hapticFeedback.selectionClick());
    widget.bare?.value = false;
    tools.write();
  }

  @override
  void dispose() {
    widget.note?.clear(this);
    widget.menu?.clear(this);
    widget.reader?.removeListener(_asked);
    _reporter?.dispose();
    _found.dispose();
    _pop.dispose();
    disposeMoves();
    document.removeListener(_documentChanged);
    tools.dispose();
    tiles.dispose();
    pictures.dispose();
    live.dispose();
    _focus.dispose();
    _page.dispose();
    super.dispose();
  }

  void _documentChanged() {
    _sayPage();
    if (document.generation != _generation) {
      _generation = document.generation;
      setState(() => _layout = PdfLayout(document.sizes));
      _found.again();
    }
    _viewChanged();
  }

  /// After the frame: the ink of the pages near the view read, the drawings it needs asked
  /// for, the page number moved on.
  void _viewChanged() {
    if (_wanting) return;
    _wanting = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _wanting = false;
      if (!mounted || viewSize.isEmpty) return;
      final seen = viewport.visibleWorld(viewSize), near = seen.inflate(seen.height / 2);
      final pages = _layout.pagesIn(near).toSet();
      for (final page in pages) {
        document.want(page);
      }
      pictures.keepOnly(pages);
      tiles.want(PdfTiles.wanted(_layout, seen, viewport.scale * _pixelRatio));
      if (_layout.count > 0) _page.value = _layout.pageAt(seen.center.dy);
      if (!glide.moving) widget.reader?.show(pageNow);
      final beside = viewSize.width - viewport.offset.dx - _layout.width * viewport.scale;
      // The pen's tools at the right edge take the small pages' place.
      widget.reader?.stripFits = beside >= _stripRoom && !(tools.writing && _toolsRoom.right > 0);
    });
  }

  void _stroke(InkTool tool, double width, Float64List points) {
    final color = tools.styleOf(tools.tool).color, argb = _palette?.ink(color).toARGB32();
    if (argb == null) return;
    final drawn = InkStroke(tool: tool, color: color, width: width, points: points);
    if (addStroke(document, _layout, drawn, argb)) unawaited(askAboutPdfEncryption(context, ref));
  }

  void _pressed() {
    tools.styling = null;
    if (!_focus.hasFocus) _focus.requestFocus();
  }

  bool get _phone => widget.bare != null && !_wide;

  void _toggleBare() => widget.bare!.value = !widget.bare!.value;

  @override
  Widget build(BuildContext context) {
    final outer = context.theme, app = outer.colors;
    final look = (
      gap: deskColor(app),
      shadow: sheetShadow(app),
      match: FoundColors.other,
      shown: FoundColors.shown,
      accent: app.primary,
      roundness: context.tokens.roundness,
    );
    _pixelRatio = MediaQuery.devicePixelRatioOf(context);
    final padding = MediaQuery.paddingOf(context);
    final editable = document.canEdit;
    _toolsRoom = PdfControls.toolsRoom(context, ref);
    final stand = ToolbarStand.of(context, ref);
    if (stand.isPhone && editable) {
      final item = toolbarPositionMenu(edge: stand.edge, onEdge: (edge) => stand.keep(ref, edge));
      widget.menu?.set(this, (_) => [item]);
    } else {
      widget.menu?.clear(this);
    }
    _stripRoom = PdfStrip.roomOf(context);
    return BrightnessTheme(
      brightness: Brightness.light,
      child: Builder(
        builder: (context) {
          final palette = _palette = CanvasPalette.of(context);
          return LayoutBuilder(
            builder: (context, box) {
              return ListenableBuilder(
                listenable: tools,
                builder: (context, _) {
                  // A phone's row of buttons goes while the tools are out.
                  final row = _wide || tools.writing ? 0.0 : PdfControls.phoneRow - context.tokens.gap / 2;
                  final free = EdgeInsets.fromLTRB(
                    paperEdge,
                    padding.top + row + paperPadding,
                    paperEdge,
                    _wide ? PdfControls.barRoom(context) : padding.bottom + paperPadding,
                  );
                  _coverFor(
                    (widget.find?.isOpen ?? false)
                        ? MediaQuery.viewInsetsOf(context).bottom + paperPadding
                        : 0,
                  );
                  placeView(box.biggest, free, wide: _wide, place: widget.place, page: widget.page);
                  if (_page.value == 0) _viewChanged();
                  return CallbackShortcuts(
                    bindings: pdfKeys(document, tools, readingKeys),
                    child: Focus(
                      focusNode: _focus,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          // The pages and the ink stay inside the view (a zoomed page is
                          // bigger than it).
                          ClipRect(child: _pages(look, palette, editable)),
                          IgnorePointer(
                            child: ClipRect(
                              child: CustomPaint(
                                painter: LivePainter(
                                  live: live,
                                  viewport: viewport,
                                  ring: palette.dim,
                                  clip: () => _layout.pagesPath(viewport.visibleWorld(viewSize)),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: padding.top + 12 + (tools.writing ? _toolsRoom.top : 0),
                            left: 12,
                            right: 12,
                            child: _appThemed(outer, SaveProblemBanner(document: document, what: 'the ink')),
                          ),
                          _appThemed(
                            outer,
                            PdfControls(
                              document: document,
                              tools: tools,
                              page: palette,
                              moves: this,
                              pageNow: _page,
                              reader: widget.reader,
                              find: widget.find,
                              onWrite: _write,
                              bare: _wide ? null : widget.bare,
                              onShare: widget.onShare,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  /// [child] back in the app's own theme: the toolbar follows the appearance (dark mode too); only
  /// the pages and their ink are always light.
  static Widget _appThemed(FThemeData theme, Widget child) => FBasicTheme(
    data: theme,
    child: IconTheme.merge(
      data: IconThemeData(color: theme.colors.foreground),
      child: child,
    ),
  );

  Widget _pages(PdfLook look, CanvasPalette palette, bool editable) {
    final tool = tools.tool, style = tools.styleOf(tool), viewing = tool == CanvasTool.select || !editable;
    final pages = CustomPaint(
      painter: PdfPainter(
        document: document,
        layout: _layout,
        viewport: viewport,
        tiles: tiles,
        pictures: pictures,
        tools: tools,
        found: _found,
        pop: _pop.value,
        look: look,
        pixelRatio: _pixelRatio,
      ),
      child: const SizedBox.expand(),
    );
    return BoardWheel(
      viewport: viewport,
      child: Listener(
        onPointerDown: (_) => _pressed(),
        child: GestureDetector(
          supportedDevices: const {
            PointerDeviceKind.touch,
            PointerDeviceKind.stylus,
            PointerDeviceKind.invertedStylus,
            PointerDeviceKind.mouse,
          },
          onScaleStart: viewing ? scaleStart : null,
          onScaleUpdate: viewing ? scaleUpdate : null,
          onScaleEnd: viewing ? (d) => viewport.release(d.velocity.pixelsPerSecond) : null,
          onTap: _phone && !tools.writing ? _toggleBare : null,
          onDoubleTapDown: viewing ? (d) => doubleTapAt = d.localPosition : null,
          onDoubleTap: viewing ? doubleTap : null,
          child: InkInput(
            enabled: !viewing,
            tool: tool,
            ink: tools.inkOf(tool),
            shape: tool == CanvasTool.shapes ? tools.shape : null,
            color: palette.ink(style.color),
            width: style.width,
            viewport: viewport,
            live: live,
            environment: ref.watch(inkEnvironmentProvider),
            onStroke: _stroke,
            onErase: tool == CanvasTool.lasso ? _lasso : _eraser,
            onToggleEraser: tools.toggleEraser,
            child: pages,
          ),
        ),
      ),
    );
  }
}

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../ink/canvas_palette.dart';
import '../surface/page_counter.dart';
import '../surface/toolbar_dock.dart';
import '../surface/toolbar_edge.dart';
import '../surface/toolbar_stand.dart';
import '../surface/wide_bottom.dart';
import '../surface/zoom_steps.dart';
import '../workspace/workspace.dart' show PageFind;
import 'pdf_document.dart';
import 'pdf_moves.dart';
import 'pdf_pages_sheet.dart';
import 'pdf_reader.dart';
import 'pdf_toolbar.dart';
import 'pdf_tools.dart';

/// What floats over a PDF. On a phone a row under the page's top: Pages, Find, Share and Write; in a wider
/// page a bar at the bottom with the page, the zoom and Write (the others are in the page's header).
/// Written on, the pen's tools at the edge chosen for canvases, the row or the bar gone. On a phone they can
/// be dragged to another edge ([ToolbarDock]). Fills its stack; taps elsewhere go
/// through.
class PdfControls extends ConsumerWidget {
  const PdfControls({
    super.key,
    required this.document,
    required this.tools,
    required this.page,
    required this.moves,
    required this.pageNow,
    required this.onWrite,
    this.reader,
    this.find,
    this.bare,
    this.onShare,
  });

  final PdfDocument document;
  final PdfTools tools;

  /// The white pages' colours ([PdfToolbar.page]).
  final CanvasPalette page;
  final PdfMoves moves;
  final ValueNotifier<int> pageNow;
  final VoidCallback onWrite;
  final PdfReader? reader;
  final PageFind? find;

  /// A phone's: the pages alone, without the bars.
  final ValueNotifier<bool>? bare;

  /// Shares the file, by the button at a place (global); none where it can't.
  final ValueChanged<Rect>? onShare;

  static const _margin = 16.0, _gap = 12.0, _row = 48.0;

  /// About what Write takes of the bar, with the bar's own edges.
  static const _write = 110.0;

  /// What a wide page's bar takes of its bottom, a gap over it.
  static double barRoom(BuildContext context) => wideBottom(context) + _margin + ToolbarMetrics.height + _gap;

  /// The height of a phone's row, its line with it.
  static const phoneRow = _row + 1;

  /// What the tools take of the view at their edge; nothing at a wide page's bottom, which keeps [barRoom].
  static EdgeInsets toolsRoom(BuildContext context, WidgetRef ref) {
    const bar = ToolbarMetrics.height + _margin;
    final stand = ToolbarStand.of(context, ref);
    // The Duo's strip is beside the page's words.
    if (stand.inStrip(stand.edge)) return EdgeInsets.zero;
    return switch (stand.edge) {
      ToolbarEdge.bottom => EdgeInsets.only(bottom: stand.isPhone ? bar : 0),
      ToolbarEdge.top => const EdgeInsets.only(top: bar),
      ToolbarEdge.left => const EdgeInsets.only(left: bar),
      ToolbarEdge.right => const EdgeInsets.only(right: bar),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stand = ToolbarStand.of(context, ref), edge = stand.edge;
    final writing = tools.writing && document.canEdit;
    if (stand.isPhone) return _phone(context, ref, stand, writing: writing);
    return LayoutBuilder(
      builder: (context, box) => Stack(
        fit: StackFit.expand,
        children: [
          _reading(context, box.maxWidth, writing: writing),
          if (writing)
            Padding(
              padding:
                  MediaQuery.paddingOf(context).copyWith(bottom: wideBottom(context)) +
                  const EdgeInsets.all(_margin),
              child: Align(alignment: edge.alignment, child: _toolbar(edge)),
            ),
        ],
      ),
    );
  }

  Widget _toolbar(ToolbarEdge edge, [Widget Function(Widget bar)? grip]) =>
      PdfToolbar(document: document, tools: tools, page: page, edge: edge, grip: grip);

  /// A wide page's bar: the page, the zoom and Write. The pen's tools take its place.
  Widget _reading(BuildContext context, double width, {required bool writing}) {
    final count = document.pageCount, canWrite = document.canEdit;
    // The bar of screens over the left corner: a narrow page's bar goes to the right of it.
    final beside = barOverCorner(context) ? barOfScreensRoom : _margin;
    final full = PageCounter.widthOf(count) + ZoomSteps.width + 2 * ToolbarDivider.width + _write;
    final counts = count > 1 && width >= full + 2 * _margin;
    final middle = width >= full + 2 * beside;
    return Padding(
      padding:
          MediaQuery.paddingOf(context).copyWith(bottom: wideBottom(context)) +
          EdgeInsets.fromLTRB(middle ? _margin : beside, 0, _margin, _margin),
      child: Align(
        alignment: middle ? Alignment.bottomCenter : Alignment.bottomRight,
        child: Appear(
          visible: ActiveSide.of(context) && !writing,
          alignment: Alignment.bottomCenter,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: ToolbarPill(
              key: const Key('pdf-reading-bar'),
              child: ListenableBuilder(
                listenable: Listenable.merge([moves.viewport, pageNow]),
                builder: (context, _) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (counts) ...[
                      PageCounter(
                        page: pageNow.value.clamp(0, count - 1),
                        count: count,
                        onPage: moves.goToPage,
                      ),
                      const ToolbarDivider(),
                    ],
                    ZoomSteps(
                      scale: moves.viewport.scale,
                      fits: moves.fitsWhole,
                      onZoom: moves.zoomBy,
                      onFit: moves.showWhole,
                    ),
                    if (canWrite) ...[const ToolbarDivider(), _writeButton()],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _writeButton() => ToolbarButton(
    key: const Key('pdf-write'),
    icon: const Icon(AppIcons.write),
    label: 'Write',
    text: 'Write',
    primary: true,
    onPress: onWrite,
  );

  Widget _phone(BuildContext context, WidgetRef ref, ToolbarStand stand, {required bool writing}) {
    final safe = MediaQuery.paddingOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          // From the top bar's edge: the page's top has a little room under it.
          top: safe.top - context.tokens.gap / 2,
          left: 0,
          right: 0,
          child: ListenableBuilder(
            listenable: Listenable.merge([bare]),
            builder: (context, _) => _phoneRow(context, writing: writing, bare: bare?.value ?? false),
          ),
        ),
        if (writing)
          ToolbarDock(
            stand: stand,
            insets: (edge) => stand.phoneInsets(context, edge),
            onEdge: (edge) => stand.keep(ref, edge),
            onDrag: () => tools.styling = null,
            builder: (context, edge, grip) => _toolbar(edge, grip),
          ),
      ],
    );
  }

  /// The row under the page's top. Written on it goes up under it, and its line stays.
  Widget _phoneRow(BuildContext context, {required bool writing, required bool bare}) {
    final sides = MediaQuery.viewPaddingOf(context), find = this.find, reader = this.reader;
    return IgnorePointer(
      ignoring: writing || bare,
      child: ExcludeSemantics(
        excluding: writing || bare,
        child: AnimatedOpacity(
          opacity: bare ? 0 : 1,
          duration: context.motion(Motion.appearTouch),
          child: AnimatedSlide(
            offset: Offset(0, writing ? -_row / phoneRow : 0),
            duration: context.motion(Motion.sheet),
            curve: Motion.ease,
            child: ColoredBox(
              key: const Key('pdf-bar'),
              color: context.theme.colors.background,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: _row,
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: math.max(8, sides.left),
                        right: math.max(16, sides.right),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            // Smaller on a narrow phone or with large text.
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Row(
                                children: [
                                  if (reader != null && document.pageCount > 1)
                                    ToolbarButton(
                                      key: const Key('pdf-pages'),
                                      icon: const Icon(FLucideIcons.layoutGrid),
                                      label: 'Pages',
                                      text: 'Pages',
                                      onPress: () => unawaited(openPdfPages(context, document.path, reader)),
                                    ),
                                  if (find != null)
                                    ToolbarButton(
                                      key: const Key('pdf-find'),
                                      icon: const Icon(AppIcons.search),
                                      label: 'Find',
                                      text: 'Find',
                                      onPress: find.show,
                                    ),
                                  if (onShare case final onShare?)
                                    Builder(
                                      builder: (context) => ToolbarButton(
                                        key: const Key('pdf-share'),
                                        icon: const Icon(AppIcons.share),
                                        label: 'Share',
                                        text: 'Share',
                                        onPress: () {
                                          final box = context.findRenderObject()! as RenderBox;
                                          onShare(box.localToGlobal(Offset.zero) & box.size);
                                        },
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          if (document.canEdit) _writeButton(),
                        ],
                      ),
                    ),
                  ),
                  const Rule(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

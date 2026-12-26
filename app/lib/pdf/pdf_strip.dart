import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../design/design.dart';
import '../surface/desk.dart';
import '../workspace/workspace.dart' show PageFind;
import 'pdf_controls.dart';
import 'pdf_document.dart';
import 'pdf_painter.dart';
import 'pdf_reader.dart';
import 'pdf_tiles.dart';

/// The small pages over the desk at a wide PDF's right: a tap goes there, the page being read lit and kept
/// in view. The page doesn't move for them: they fade away where it needs the room ([PdfReader.stripFits]).
class PdfStrip extends StatelessWidget {
  const PdfStrip({super.key, required this.document, required this.reader, required this.shown, this.find});

  final PdfDocument document;
  final PdfReader reader;

  /// Its box is over the page's top right while it is open.
  final PageFind? find;

  /// Wanted here; it shows when it fits too.
  final bool shown;

  static const _width = 124.0, _margin = 16.0;

  /// The desk it takes beside the page. The page's edge may go a little under it.
  static double roomOf(BuildContext context) => _width * context.tokens.scaling + _margin;

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context), colors = context.theme.colors;
    final corners = BorderRadius.all(context.tokens.corner(14));
    return ListenableBuilder(
      listenable: Listenable.merge([find]),
      builder: (context, child) => AnimatedPadding(
        duration: context.glide,
        curve: Motion.ease,
        padding: EdgeInsets.fromLTRB(
          0,
          safe.top + ((find?.isOpen ?? false) ? PageFind.boxRoom : _margin),
          safe.right + _margin,
          PdfControls.barRoom(context),
        ),
        child: child,
      ),
      child: Align(
        alignment: Alignment.centerRight,
        child: ListenableBuilder(
          listenable: reader,
          builder: (context, child) => Appear(
            visible: shown && reader.stripFits,
            comes: true,
            alignment: Alignment.centerRight,
            child: child!,
          ),
          child: Container(
            key: const Key('pdf-strip'),
            width: _width * context.tokens.scaling,
            foregroundDecoration: BoxDecoration(
              borderRadius: corners,
              border: Border.all(color: colors.border),
            ),
            decoration: BoxDecoration(
              borderRadius: corners,
              // The desk, or the page's edge, shows through.
              color: colors.background.withValues(alpha: 0.8),
            ),
            clipBehavior: Clip.antiAlias,
            child: PdfPages(
              document: document,
              reader: reader,
              side: context.tokens.gap,
              end: context.tokens.gap,
              hugs: true,
            ),
          ),
        ),
      ),
    );
  }
}

/// A PDF's pages small, [columns] a row, each with its number under it.
class PdfPages extends StatefulWidget {
  const PdfPages({
    super.key,
    required this.document,
    required this.reader,
    this.columns = 1,
    this.side = 0,
    this.end = 0,
    this.large = false,
    this.hugs = false,
    this.onPicked,
  });

  final PdfDocument document;
  final PdfReader reader;
  final int columns;

  /// The margin left and right, and the room kept after the last row.
  final double side, end;

  /// The numbers as large as a phone's words.
  final bool large;

  /// No higher than its pages.
  final bool hugs;
  final VoidCallback? onPicked;

  @override
  State<PdfPages> createState() => PdfPagesState();
}

class PdfPagesState extends State<PdfPages> with SingleTickerProviderStateMixin {
  // Small drawings: a hundred pages or so.
  late final _tiles = PdfTiles(widget.document, budget: 24 << 20);
  final _pictures = PdfInkPictures();
  final _scroll = ScrollController();

  /// Where each row starts, and the last one's end.
  var _starts = <double>[0];
  double _width = 0, _pixelRatio = 2;
  int? _shownPage;

  /// The ground under the page being read, on its way from [_litFrom] (null: it is there).
  late final _light = AnimationController(vsync: this, value: 1);
  Rect? _litFrom;

  double get _gap => context.tokens.gap / 2;
  double get _label => 24 * context.tokens.scaling;

  /// The room round a page in its tile, which is lit.
  double get _inset => 10 * context.tokens.scaling;
  double get _top => _gap * 2;
  int get _rows => _starts.length - 1;

  /// Page [page]'s tile, in the list.
  Rect _tile(int page) {
    final row = (page ~/ widget.columns).clamp(0, _rows > 0 ? _rows - 1 : 0), column = page % widget.columns;
    return Rect.fromLTWH(
      widget.side + column * (_width + _gap),
      _top + (_rows == 0 ? 0 : _starts[row]),
      _width,
      _inset + _heightOf(page) + _label,
    );
  }

  /// The lit ground now, in the list.
  Rect? _lit() {
    final page = _shownPage;
    if (page == null || page >= widget.document.pageCount) return null;
    final to = _tile(page);
    return Rect.lerp(_litFrom ?? to, to, Motion.ease.transform(_light.value));
  }

  /// The same on the view, scrolled.
  @visibleForTesting
  Rect? get litOnView => _lit()?.shift(Offset(0, -_scroll.offset));

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_want);
    widget.document.addListener(_changed);
    widget.reader.addListener(_follow);
  }

  @override
  void didUpdateWidget(PdfPages oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reader == widget.reader) return;
    oldWidget.reader.removeListener(_follow);
    widget.reader.addListener(_follow);
  }

  @override
  void dispose() {
    widget.document.removeListener(_changed);
    widget.reader.removeListener(_follow);
    _light.dispose();
    _scroll.dispose();
    _tiles.dispose();
    _pictures.dispose();
    super.dispose();
  }

  void _changed() {
    // Another version of the file may have other pages; new strokes only draw again.
    if (mounted) setState(() {});
  }

  double get _pageWidth => math.max(8, _width - 2 * _inset);

  double _heightOf(int page) {
    final (w, h) = widget.document.pageSize(page);
    final across = _pageWidth;
    return (across * h / math.max(w, 1)).clamp(8, across * 4);
  }

  void _measure(double across) {
    _width = math.max(8, (across - 2 * widget.side - (widget.columns - 1) * _gap) / widget.columns);
    final count = widget.document.pageCount;
    _starts = [0];
    for (var first = 0; first < count; first += widget.columns) {
      var tall = 0.0;
      for (var p = first; p < math.min(count, first + widget.columns); p++) {
        tall = math.max(tall, _heightOf(p));
      }
      _starts.add(_starts.last + _inset + tall + _label + _gap);
    }
  }

  /// Draws what shows, and the rows just outside it.
  void _want() {
    if (!mounted || !_scroll.hasClients || !_scroll.position.hasContentDimensions) return;
    final position = _scroll.position;
    final from = position.pixels - 200, to = position.pixels + position.viewportDimension + 200;
    final keys = <TileKey>[], pages = <int>{};
    for (var row = 0; row < _rows; row++) {
      if (_starts[row + 1] < from || _starts[row] > to) continue;
      for (var i = 0; i < widget.columns; i++) {
        final page = row * widget.columns + i;
        if (page >= widget.document.pageCount) break;
        widget.document.want(page);
        pages.add(page);
        keys.add(_key(page));
      }
    }
    _tiles.want(keys);
    _pictures.keepOnly(pages);
  }

  TileKey _key(int page) {
    final (w, _) = widget.document.pageSize(page);
    return (
      page: page,
      level: PdfTiles.levelFor(_pageWidth / math.max(w, 1) * _pixelRatio),
      column: -1,
      row: -1,
    );
  }

  /// The page being read is lit and kept in view.
  void _follow() {
    if (!mounted) return;
    setState(() {});
    _show();
  }

  void _show() {
    final page = widget.reader.page, first = _shownPage == null;
    if (page == _shownPage || !_scroll.hasClients || _rows == 0) return;
    final was = _lit(), position = _scroll.position, view = position.viewportDimension;
    _shownPage = page;
    final tile = _tile(page), row = (page ~/ widget.columns).clamp(0, _rows - 1);
    final top = _starts[row], bottom = _starts[row + 1];
    final seen = top >= position.pixels && bottom <= position.pixels + view;
    final to = ((top + bottom - view) / 2).clamp(0.0, position.maxScrollExtent);
    if (first) {
      setState(() => _litFrom = null);
      if (!seen) _scroll.jumpTo(to);
      return;
    }
    // From far away only the last bit of the way is shown.
    final away = was == null ? 0.0 : was.top - tile.top;
    setState(() => _litFrom = was?.shift(Offset(0, away.clamp(-view, view) - away)));
    _light.duration = context.glide;
    _light.duration == Duration.zero ? _light.value = 1 : _light.forward(from: 0).ignore();
    if (seen) return;
    final far = position.pixels - to;
    if (far.abs() > view) _scroll.jumpTo(to + view * far.sign);
    unawaited(position.glideTo(to, context.glide));
  }

  @override
  Widget build(BuildContext context) {
    _pixelRatio = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        _measure(box.maxWidth);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (_shownPage == null) _show();
          _want();
        });
        final colors = context.theme.colors;
        return CustomPaint(
          painter: _LitPage(
            tile: _lit,
            scroll: _scroll,
            light: _light,
            color: colors.primary.withValues(alpha: 0.12),
            corner: context.tokens.corner(10),
          ),
          child: ListView.builder(
            controller: _scroll,
            shrinkWrap: widget.hugs,
            padding: EdgeInsets.fromLTRB(widget.side, _top, widget.side, widget.end),
            itemCount: _rows,
            itemExtentBuilder: (i, _) => i < _rows ? _starts[i + 1] - _starts[i] : null,
            itemBuilder: (context, row) => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: _gap,
              children: [
                for (var i = 0; i < widget.columns; i++)
                  if (row * widget.columns + i < widget.document.pageCount) _page(row * widget.columns + i),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _page(int page) {
    final colors = context.theme.colors, current = page == widget.reader.page;
    return FTappable(
      key: ValueKey('pdf-page-${page + 1}'),
      semanticsLabel: 'Page ${page + 1}',
      selected: current,
      onPress: () {
        widget.reader.go(page);
        widget.onPicked?.call();
      },
      builder: (context, variants, child) {
        final hovered = !current && variants.contains(FTappableVariant.hovered);
        return DecoratedBox(
          decoration: BoxDecoration(
            color: colors.secondary.withValues(alpha: hovered ? 1 : 0),
            borderRadius: BorderRadius.all(context.tokens.corner(10)),
          ),
          child: child,
        );
      },
      child: SizedBox(
        width: _width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: _inset),
            Container(
              width: _pageWidth,
              height: _heightOf(page),
              decoration: BoxDecoration(boxShadow: [sheetShadow(colors)]),
              foregroundDecoration: BoxDecoration(
                border: Border.all(color: colors.foreground.withValues(alpha: 0.1)),
              ),
              child: CustomPaint(
                painter: _SmallPage(
                  document: widget.document,
                  page: page,
                  drawing: _key(page),
                  tiles: _tiles,
                  pictures: _pictures,
                ),
              ),
            ),
            SizedBox(
              height: _label,
              child: Center(
                child: AnimatedDefaultTextStyle(
                  duration: context.glide,
                  curve: Motion.ease,
                  style:
                      (current
                              ? (widget.large ? context.text.sm : context.text.xs).semiBold.copyWith(
                                  color: colors.primary,
                                )
                              : (widget.large ? context.text.mutedSm : context.text.mutedXs))
                          .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                  child: Text('${page + 1}'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The ground of the page being read, under the list: it slides from page to page and goes with the scroll.
class _LitPage extends CustomPainter {
  _LitPage({
    required this.tile,
    required this.scroll,
    required Animation<double> light,
    required this.color,
    required this.corner,
  }) : super(repaint: Listenable.merge([scroll, light]));

  final Rect? Function() tile;
  final ScrollController scroll;
  final Color color;
  final Radius corner;

  @override
  void paint(Canvas canvas, Size size) {
    final tile = this.tile();
    if (tile == null || !scroll.hasClients) return;
    canvas
      ..clipRect(Offset.zero & size)
      ..drawRRect(
        RRect.fromRectAndRadius(tile.shift(Offset(0, -scroll.position.pixels)), corner),
        Paint()..color = color,
      );
  }

  @override
  bool shouldRepaint(_LitPage old) => true;
}

/// A page small: PDFium's drawing with the app's strokes over it, white until it is made.
class _SmallPage extends CustomPainter {
  _SmallPage({
    required this.document,
    required this.page,
    required this.drawing,
    required this.tiles,
    required this.pictures,
  }) : super(repaint: Listenable.merge([document, tiles]));

  final PdfDocument document;
  final int page;
  final TileKey drawing;
  final PdfTiles tiles;
  final PdfInkPictures pictures;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    canvas
      ..clipRect(all)
      ..drawRect(all, Paint()..color = const Color(0xFFFFFFFF));
    if (page >= document.pageCount) return;
    if (tiles.image(drawing) case final image?) {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        all,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    final ink = document.inkOn(page);
    if (ink == null) return;
    if (pictures.of(page, ink) case final picture?) {
      canvas
        ..scale(size.width / math.max(document.pageSize(page).$1, 1))
        ..drawPicture(picture);
    }
  }

  @override
  bool shouldRepaint(_SmallPage old) =>
      old.document != document || old.page != page || old.drawing != drawing;
}

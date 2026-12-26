import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../ink/canvas_palette.dart';
import '../../surface/board_viewport.dart';
import '../../surface/desk.dart';
import '../cards/canvas_card.dart' show canvasFileBytesProvider;
import 'dot_grid.dart';
import 'paper_pdf.dart';

// Paper canvases on the board (CANVAS.md §4 "Paper"): the desk around the pages, the theme of their
// tone, and the pages themselves under everything.

/// How a page looks: its colour and what is printed on it, in its tone's theme.
@immutable
class PaperLook {
  const PaperLook({required this.page, required this.print, required this.shadow});

  /// [colors]: the theme the page is drawn in (its tone's brightness).
  factory PaperLook.of(FColors colors, PaperTone tone) {
    final dark = colors.brightness == Brightness.dark;
    return PaperLook(
      page: switch (tone) {
        PaperTone.white => CanvasPalette.white,
        PaperTone.cream => CanvasPalette.cream,
        _ when dark => Color.lerp(colors.background, colors.secondary, 0.5)!,
        _ => colors.background,
      },
      print: colors.foreground.withValues(alpha: dark ? 0.2 : 0.16),
      shadow: colors.foreground.withValues(alpha: dark ? 0.0 : 0.14),
    );
  }

  final Color page, print, shadow;

  @override
  bool operator ==(Object other) =>
      other is PaperLook && other.page == page && other.print == print && other.shadow == shadow;
  @override
  int get hashCode => Object.hash(page, print, shadow);
}

/// What the board is drawn on: an endless canvas's background (the device's `grid`), or a
/// paper canvas's pages' look.
typedef BoardLook = ({PaperLook? paper, BoardGrid grid});

/// The board's surroundings for [doc]'s kind of canvas: an endless canvas on the theme's
/// background; a paper canvas on its desk (the app's muted colour, the background in dark
/// mode), the board in the theme of its pages' tone (a PDF's pages: light, as they are
/// white, so ink in the default colour shows on them). Rebuilds [builder] only when the kind
/// or the tone changes (told by [changes]), or the device's background.
class PaperScope extends ConsumerStatefulWidget {
  const PaperScope({super.key, required this.changes, required this.doc, required this.builder});

  final Listenable changes;
  final CanvasDoc? Function() doc;
  final Widget Function(BuildContext context, BoardLook look) builder;

  @override
  ConsumerState<PaperScope> createState() => _PaperScopeState();
}

class _PaperScopeState extends ConsumerState<PaperScope> {
  late (bool, PaperTone) _kind = _read();

  (bool, PaperTone) _read() {
    final paper = widget.doc()?.paper;
    return (paper != null, paper?.style == PaperStyle.pdf ? PaperTone.white : paper?.tone ?? PaperTone.white);
  }

  void _changed() {
    final kind = _read();
    if (kind != _kind) setState(() => _kind = kind);
  }

  @override
  void initState() {
    super.initState();
    widget.changes.addListener(_changed);
  }

  @override
  void didUpdateWidget(PaperScope old) {
    super.didUpdateWidget(old);
    if (old.changes != widget.changes) {
      old.changes.removeListener(_changed);
      widget.changes.addListener(_changed);
    }
    _kind = _read();
  }

  @override
  void dispose() {
    widget.changes.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final grid = ref.watch(BoardGrid.preference.provider);
    final app = context.theme.colors;
    final (paper, tone) = _kind;
    final brightness = switch (tone.isDark) {
      final dark? when paper => dark ? Brightness.dark : Brightness.light,
      _ => app.brightness,
    };
    return ColoredBox(
      color: paper ? deskColor(app) : app.background,
      child: BrightnessTheme(
        brightness: brightness,
        child: Builder(
          builder: (context) => widget.builder(context, (
            paper: paper ? PaperLook.of(context.theme.colors, tone) : null,
            grid: grid,
          )),
        ),
      ),
    );
  }
}

/// A paper canvas's pages, in canvas points under everything: each a sheet in [look]'s colour
/// with a soft shadow, its style printed on it (rules, a grid, dots, the vault's image, or a
/// PDF's page, drawn as sharp as the zoom needs). Only the pages near the view are built.
class PaperPages extends StatefulWidget {
  const PaperPages({
    super.key,
    required this.paper,
    required this.look,
    required this.viewport,
    required this.size,
  });

  final CanvasPaper paper;
  final PaperLook look;
  final BoardViewport viewport;
  final Size size;

  @override
  State<PaperPages> createState() => _PaperPagesState();
}

class _PaperPagesState extends State<PaperPages> {
  late (int, int)? _near = _nearView();

  /// A PDF page's pixels per point at the zoom (on the screen's [_ratio]).
  double _ppp = 1, _ratio = 1;

  double _pixels() =>
      widget.paper.style == PaperStyle.pdf ? pdfPixelsPerPoint(widget.viewport.scale, _ratio) : 1;

  @override
  void initState() {
    super.initState();
    widget.viewport.addListener(_moved);
  }

  @override
  void didUpdateWidget(PaperPages old) {
    super.didUpdateWidget(old);
    if (old.viewport != widget.viewport) {
      old.viewport.removeListener(_moved);
      widget.viewport.addListener(_moved);
    }
    _near = _nearView();
  }

  @override
  void dispose() {
    widget.viewport.removeListener(_moved);
    super.dispose();
  }

  void _moved() {
    final near = _nearView(), ppp = _pixels();
    if (near != _near || ppp != _ppp) {
      setState(() {
        _near = near;
        _ppp = ppp;
      });
    }
  }

  /// The first and last pages within half a view of the screen; null: none.
  (int, int)? _nearView() {
    final paper = widget.paper, frame = paper.frame;
    final view = widget.viewport.visibleWorld(widget.size);
    final area = view.inflate(view.longestSide / 2);
    if (area.right < frame.left ||
        area.left > frame.right ||
        area.bottom < frame.top ||
        area.top > frame.bottom) {
      return null;
    }
    return (paper.pageAt(area.top), paper.pageAt(area.bottom));
  }

  @override
  Widget build(BuildContext context) {
    final paper = widget.paper;
    final near = _near;
    _ratio = MediaQuery.devicePixelRatioOf(context);
    _ppp = _pixels();
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (near != null)
          for (var i = near.$1; i <= near.$2; i++)
            if (paper.page(i) case final r)
              Positioned(
                key: ValueKey('paper-page-$i'),
                left: r.left,
                top: r.top,
                width: r.width,
                height: r.height,
                child: RepaintBoundary(
                  child: _Sheet(paper: paper, look: widget.look, index: i, pixelsPerPoint: _ppp),
                ),
              ),
      ],
    );
  }
}

/// Page [index].
class _Sheet extends StatelessWidget {
  const _Sheet({required this.paper, required this.look, required this.index, required this.pixelsPerPoint});

  final CanvasPaper paper;
  final PaperLook look;
  final int index;
  final double pixelsPerPoint;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: look.page,
      boxShadow: [BoxShadow(color: look.shadow, blurRadius: 10, offset: const Offset(0, 2))],
    ),
    child: switch ((paper.style, paper.image, VaultPath.tryParse(paper.pdf ?? ''))) {
      (PaperStyle.image, final String image, _) => _PageImage(image),
      (PaperStyle.pdf, _, final VaultPath pdf) => PaperPdfPage(
        path: pdf,
        index: index,
        pixelsPerPoint: pixelsPerPoint,
      ),
      (final style, _, _) => CustomPaint(
        painter: PaperPrint(style, paper.spacing, look.print),
        size: Size.infinite,
      ),
    },
  );
}

/// The vault's image as the page, covering it (cut to the page's shape when it is another).
class _PageImage extends ConsumerWidget {
  const _PageImage(this.path);

  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final file = VaultPath.tryParse(path);
    final Uint8List? bytes = file == null ? null : ref.watch(canvasFileBytesProvider(file)).value;
    if (bytes == null) return const SizedBox.expand();
    return Image(
      image: CappedImage.memory(bytes),
      key: const Key('paper-image'),
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => const SizedBox.expand(),
    );
  }
}

/// What is printed on a page, in page points, [spacing] apart: rules from 72 down to 36 above
/// the bottom, squares, or dots.
class PaperPrint extends CustomPainter {
  PaperPrint(this.style, this.spacing, this.color);

  final PaperStyle style;
  final double spacing;
  final Color color;

  static const firstRule = 72.0, lastRule = 36.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    switch (style) {
      case PaperStyle.lined:
        paint.strokeWidth = 0.75;
        for (var y = firstRule; y <= size.height - lastRule; y += spacing) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
        }
      case PaperStyle.grid:
        paint.strokeWidth = 0.5;
        for (var x = spacing; x < size.width; x += spacing) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
        }
        for (var y = spacing; y < size.height; y += spacing) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
        }
      case PaperStyle.dots:
        final points = <double>[];
        for (var y = spacing; y < size.height; y += spacing) {
          for (var x = spacing; x < size.width; x += spacing) {
            points
              ..add(x)
              ..add(y);
          }
        }
        paint
          ..color = color.withValues(alpha: (color.a * 1.6).clamp(0, 1))
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round;
        canvas.drawRawPoints(ui.PointMode.points, Float32List.fromList(points), paint);
      case PaperStyle.blank || PaperStyle.image || PaperStyle.pdf:
    }
  }

  @override
  bool shouldRepaint(PaperPrint old) => old.style != style || old.spacing != spacing || old.color != color;
}

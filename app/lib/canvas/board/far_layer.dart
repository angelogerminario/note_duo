import 'dart:math' as math;

import 'package:flutter/rendering.dart' show CustomPainterSemantics, SemanticsProperties;
import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:obsidian_md/obsidian_md.dart';
import 'package:vault/vault.dart';

import '../../ink/canvas_palette.dart';
import '../../surface/board_viewport.dart';
import '../cards/card_strip.dart';

/// Zoomed out, a card's text is too small to read: the board shows names in its place
/// (CANVAS.md §3). Between [cardsFrom] (body text about 6.5 points) and [namesUpTo] (about 5)
/// one fades into the other as you zoom.
abstract final class FarView {
  static const cardsFrom = 0.40, namesUpTo = 0.31;

  /// How much of the names shows at [scale]: 0 the cards alone, 1 the names alone.
  static double at(double scale) => ((cardsFrom - scale) / (cardsFrom - namesUpTo)).clamp(0.0, 1.0);

  /// Whether [node] is a name from far: a picture stays a picture.
  static bool names(CanvasNode node) => switch (node.content) {
    FileContent(:final path) => VaultPath(path).kind != VaultItemKind.image,
    GroupContent() || InkContent() => false,
    _ => true,
  };

  /// Whether [node] shows as its name alone at [scale]: no buttons on it.
  static bool isName(CanvasNode node, double scale) => at(scale) == 1 && names(node);

  /// What [node] is called from far: a text card's first line, else what its strip says.
  static String nameOf(CanvasNode node, {bool use24Hour = true}) => switch (node.content) {
    TextContent(:final text) => firstLine(text),
    UnknownContent(:final type) => type,
    _ => stripTitleOf(node, use24Hour: use24Hour)?.title ?? '',
  };

  /// The first line of Markdown [text] with something to read, without its syntax.
  static String firstLine(String text) {
    final top = text.length <= 600 ? text : text.substring(0, 600);
    for (final block in splitBlocks(top)) {
      if (const {BlockKind.blank, BlockKind.frontmatter, BlockKind.rule}.contains(block.kind)) continue;
      final source = block.source, from = math.min(block.prefixLength, source.length);
      final end = source.indexOf('\n', from), to = end < 0 ? source.length : end;
      final line = block.kind == BlockKind.heading
          ? headingPlainText(source, from, to)
          : inlinePlainText(source, from, to);
      if (line.trim().isNotEmpty) return line.trim();
    }
    return '';
  }
}

/// The names laid out so far, kept while the board is open: a zoom lays a name out again only
/// when its lines would break elsewhere.
class FarNames {
  final _names = Expando<String>();
  final _laid =
      <String, ({CanvasNode node, TextStyle style, double width, (int, int) lines, TextPainter? text})>{};

  /// How wide a node's name is at [size]: its widest word, and all of it on one line.
  final _widths = Expando<({TextStyle style, double word, double line})>();

  String of(CanvasNode node) => _names[node] ??= FarView.nameOf(
    node,
    use24Hour: WidgetsBinding.instance.platformDispatcher.alwaysUse24HourFormat,
  );

  static const size = 12.0, _small = 9.5, _line = 1.25;

  /// [node]'s name in [room] on the screen, in [style]: up to three lines, smaller where a word
  /// is wider than the card or a line taller, cut with … as the last way; null where it has no
  /// room.
  TextPainter? layOut(CanvasNode node, Size room, TextStyle style, {bool center = true}) {
    final wide = _measure(node, style);
    // In steps, and no wider than the name: a zoom lays few of them out again.
    final width = math.min((room.width / 4).floor() * 4.0, wide.line);
    int fits(double size) => math.min(center ? 3 : 1, room.height ~/ (size * _line));
    final lines = (fits(size), fits(_small));
    if (_laid[node.id] case final had?
        when identical(had.node, node) && had.style == style && had.width == width && had.lines == lines) {
      return had.text;
    }
    _laid[node.id]?.text?.dispose();
    final text = _make(of(node), width, wide.word, lines, style, center);
    _laid[node.id] = (node: node, style: style, width: width, lines: lines, text: text);
    return text;
  }

  /// Measured unbounded and without …, once.
  ({TextStyle style, double word, double line}) _measure(CanvasNode node, TextStyle style) {
    if (_widths[node] case final had? when had.style == style) return had;
    final free = _text(of(node), size, null, style, TextAlign.start)..layout();
    final wide = (style: style, word: free.minIntrinsicWidth, line: free.maxIntrinsicWidth.ceilToDouble());
    free.dispose();
    return _widths[node] = wide;
  }

  static TextPainter _text(String name, double size, int? lines, TextStyle style, TextAlign align) =>
      TextPainter(
        text: TextSpan(
          text: name,
          style: style.copyWith(fontSize: size, height: _line),
        ),
        textDirection: TextDirection.ltr,
        textAlign: align,
        maxLines: lines,
        ellipsis: lines == null ? null : '…',
      );

  static TextPainter? _make(
    String name,
    double width,
    double word,
    (int, int) lines,
    TextStyle style,
    bool center,
  ) {
    final (full, small) = lines;
    if (name.isEmpty || width < math.min(20, word) || small < 1) return null;
    TextPainter at(double size, int lines) =>
        _text(name, size, lines, style, center ? TextAlign.center : TextAlign.start)..layout(maxWidth: width);
    if (!center) return at(size, 1);
    if (full > 0 && word <= width) return at(size, full);
    final text = at(_small, word * _small / size <= width ? small : 1);
    if (width >= 40 || !text.didExceedMaxLines) return text;
    // Cut short on a card this narrow it says little.
    text.dispose();
    return null;
  }

  void dispose() {
    for (final l in _laid.values) {
      l.text?.dispose();
    }
    _laid.clear();
  }
}

/// The far view's boxes with their names, drawn in canvas points under the board's transform
/// (the names at their own size on the screen): the groups' under the arrows, the cards' over
/// the full cards, which they hide as they come. A card not in [built] has no full card yet:
/// its box stays.
class FarLayer extends CustomPainter {
  FarLayer({
    required this.nodes,
    required this.names,
    required this.viewport,
    required this.view,
    required this.palette,
    required this.style,
    required this.radius,
    this.built = const {},
  }) : super(repaint: viewport);

  final List<CanvasNode> nodes;
  final FarNames names;
  final BoardViewport viewport;

  /// The board's size on the screen.
  final Size view;
  final CanvasPalette palette;
  final TextStyle style;
  final Radius radius;
  final Set<String> built;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = viewport.scale, far = FarView.at(scale);
    // The strips of groups just under the view reach into it.
    final seen = viewport.visibleWorld(view).inflate(StripGeometry.height / scale);
    void boxes(bool Function(CanvasNode node) which) {
      for (final node in nodes) {
        final f = node.frame, box = Rect.fromLTWH(f.left, f.top, f.width, f.height);
        if (seen.overlaps(box) && which(node)) _box(canvas, node, box, scale);
      }
    }

    if (far == 1) return boxes((_) => true);
    bool whole(CanvasNode node) => !node.isGroup && !built.contains(node.id);
    boxes(whole);
    if (far == 0) return;
    // One layer fades all of them: the names keep the color they are laid out in.
    canvas.saveLayer(seen, Paint()..color = Color.fromRGBO(0, 0, 0, far));
    boxes((node) => !whole(node));
    canvas.restore();
  }

  void _box(Canvas canvas, CanvasNode node, Rect box, double scale) {
    final own = palette.color(node.color), group = node.isGroup;
    final shape = RRect.fromRectAndRadius(box, radius);
    final fill = group
        ? (own ?? palette.line).withValues(alpha: 0.06)
        : own == null
        ? palette.card
        : palette.tint(own);
    final line = group ? (own ?? palette.line).withValues(alpha: 0.5) : own ?? palette.cardBorder;
    // At least a hair on the screen.
    final width = math.max(CanvasPalette.cardBorderWidth, 0.75 / scale);
    canvas
      ..drawRRect(shape, Paint()..color = fill)
      ..drawRRect(
        shape.deflate(width / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = line,
      );
    final color = group ? own ?? palette.dim : palette.text;
    final room = group
        ? Size(math.max(72, box.width * scale), FarNames.size * 1.5)
        : Size(box.width * scale - 8, box.height * scale - 3);
    final text = names.layOut(node, room, style.copyWith(color: color), center: !group);
    if (text == null) return;
    // A group's name is over its frame, a card's in its middle.
    final at = group
        ? Offset(2, -text.height - 3)
        : (Size(box.width, box.height) * scale).center(Offset(-text.width / 2, -text.height / 2));
    canvas
      ..save()
      ..translate(box.left, box.top)
      ..scale(1 / scale);
    text.paint(canvas, at);
    canvas.restore();
  }

  @override
  bool shouldRepaint(FarLayer old) =>
      !identical(old.nodes, nodes) ||
      old.viewport != viewport ||
      old.view != view ||
      old.palette != palette ||
      old.style != style ||
      old.radius != radius ||
      !identical(old.built, built);

  /// The names, for VoiceOver, once the cards themselves aren't there to be read.
  @override
  SemanticsBuilderCallback? get semanticsBuilder => FarView.at(viewport.scale) < 1
      ? null
      : (_) => [
          for (final n in nodes)
            if (names.of(n) case final name when name.isNotEmpty)
              CustomPainterSemantics(
                rect: Rect.fromLTWH(n.frame.left, n.frame.top, n.frame.width, n.frame.height),
                properties: SemanticsProperties(label: name, textDirection: TextDirection.ltr),
              ),
        ];
}

import 'dart:math' as math;

import 'geometry.dart';
import 'json.dart';
import 'model.dart';

/// A page size by name; [custom] has none of its own.
enum PaperSize {
  a4('A4', 595, 842),
  a5('A5', 420, 595),
  letter('Letter', 612, 792),
  legal('Legal', 612, 1008),
  custom('Custom', 0, 0);

  const PaperSize(this.label, this.width, this.height);

  final String label;

  /// Portrait, in canvas points (1/72 inch).
  final double width, height;

  static PaperSize? parse(String? name) => values.where((s) => s.name == name).firstOrNull;
}

/// What is printed on a page.
enum PaperStyle {
  blank('Blank'),
  lined('Lined'),
  grid('Grid'),
  dots('Dots'),
  image('Image'),

  /// A PDF's pages (CANVAS.md §4 "A PDF's pages").
  pdf('PDF');

  const PaperStyle(this.label);
  final String label;

  /// How far apart its rules, squares or dots are when it is picked, in millimetres, as printed
  /// paper has them; null for a style without any.
  double? get usualRule => switch (this) {
    lined => 7,
    grid || dots => 5,
    blank || image || pdf => null,
  };

  static PaperStyle? parse(String? name) => values.where((s) => s.name == name).firstOrNull;
}

/// A page's colour; none (null) is [white], as paper is.
enum PaperTone {
  white('White', isDark: false),
  cream('Cream', isDark: false),
  dark('Dark', isDark: true),

  /// The app's own colours, light or dark as it is.
  auto('Automatic', isDark: null);

  const PaperTone(this.label, {required this.isDark});
  final String label;

  /// Whether the board on the page is drawn in dark colours; null: as the app is.
  final bool? isDark;

  static PaperTone? parse(String? name) => values.where((s) => s.name == name).firstOrNull;
}

/// A paper canvas's pages (CANVAS.md §4 "Paper"): the stack starts at ([left], [top]) and has
/// [count] pages of [width] × [height] with [gap] between them. Read from and written to one
/// `group` node labelled "Pages" with a `noteduo.pages` field; it is never one of the
/// canvas's nodes (it can't be selected, moved or found).
final class CanvasPaper {
  CanvasPaper({
    String? id,
    this.left = 0,
    this.top = 0,
    this.size = PaperSize.a4,
    double? width,
    double? height,
    this.count = 1,
    this.style = PaperStyle.blank,
    this.rule,
    this.tone,
    this.image,
    this.pdf,
    this.raw = const {},
  }) : id = id ?? CanvasId.make(),
       width = width ?? (size == PaperSize.custom ? PaperSize.a4.width : size.width),
       height = height ?? (size == PaperSize.custom ? PaperSize.a4.height : size.height);

  static const formatVersion = 1;

  /// Canvas points in a millimetre on a page.
  static const pointsPerMm = 72 / 25.4;
  static const gap = 24.0;

  /// The node's label for Obsidian (a name given there is kept).
  static const obsidianLabel = 'Pages';

  /// Pages are never added past this many by themselves.
  static const maxPages = 999;

  /// The smallest and largest custom page side, in points.
  static const minSide = 72.0, maxSide = 14400.0;

  final String id;
  final double left, top, width, height;
  final int count;
  final PaperSize size;
  final PaperStyle style;

  /// How far apart [style]'s rules, squares or dots are, in millimetres; null in the files
  /// from before it.
  final double? rule;
  final PaperTone? tone;

  /// The vault path of the image each page shows, with [PaperStyle.image].
  final String? image;

  /// The vault path of the PDF whose pages the pages show, with [PaperStyle.pdf].
  final String? pdf;

  /// The pages of the PDF at [path] (CANVAS.md §4 "A PDF's pages"): [count] pages of the
  /// first one's size ([width] × [height], its rotation applied), named when it is one.
  static CanvasPaper ofPdf(String path, {required int count, required double width, required double height}) {
    final paper = CanvasPaper(
      size: PaperSize.custom,
      style: PaperStyle.pdf,
      pdf: path,
    ).withCustomSize(width, height);
    return paper.copyWith(count: count.clamp(1, maxPages));
  }

  /// The node as read from the file: unknown keys stay. Never modified.
  final JsonObject raw;

  /// [rule] in points; without one, what the app always drew (writing stays on its lines).
  double get spacing => switch (rule) {
    final mm? => mm * pointsPerMm,
    null => style == PaperStyle.lined ? 24 : 20,
  };

  bool get isLandscape => width > height;

  /// The stack: every page and the gaps between them.
  CanvasRect get frame => CanvasRect(left, top, width, count * height + (count - 1) * gap);

  CanvasRect page(int index) => CanvasRect(left, top + index * (height + gap), width, height);

  /// The page at height [y] (a gap counts with the page above it), clamped to the stack.
  int pageAt(double y) => ((y - top) / (height + gap)).floor().clamp(0, count - 1);

  CanvasPaper copyWith({
    double? left,
    double? top,
    PaperSize? size,
    double? width,
    double? height,
    int? count,
    PaperStyle? style,
  }) => CanvasPaper(
    id: id,
    left: left ?? this.left,
    top: top ?? this.top,
    size: size ?? this.size,
    width: width ?? this.width,
    height: height ?? this.height,
    count: count ?? this.count,
    style: style ?? this.style,
    rule: rule,
    tone: tone,
    image: image,
    pdf: pdf,
    raw: raw,
  );

  /// The pages in [size] (not [PaperSize.custom]), the orientation kept.
  CanvasPaper withSize(PaperSize size) {
    if (size == PaperSize.custom) return copyWith(size: size);
    final (w, h) = isLandscape ? (size.height, size.width) : (size.width, size.height);
    return copyWith(size: size, width: w, height: h);
  }

  /// Pages of [width] × [height] points (clamped to [minSide]…[maxSide]): a named size when
  /// they are one, else custom.
  CanvasPaper withCustomSize(double width, double height) {
    final w = width.clamp(minSide, maxSide).roundToDouble(),
        h = height.clamp(minSide, maxSide).roundToDouble();
    final named = PaperSize.values.where(
      (s) => s != PaperSize.custom && ((s.width == w && s.height == h) || (s.width == h && s.height == w)),
    );
    return copyWith(size: named.firstOrNull ?? PaperSize.custom, width: w, height: h);
  }

  /// Portrait or landscape: the sides swapped when it isn't so already.
  CanvasPaper withLandscape(bool landscape) =>
      landscape == isLandscape || width == height ? this : copyWith(width: height, height: width);

  /// Another style, its rules as far apart as usual; the same one keeps its own.
  CanvasPaper withStyle(PaperStyle style, {String? image}) => CanvasPaper(
    id: id,
    left: left,
    top: top,
    size: size,
    width: width,
    height: height,
    count: count,
    style: style,
    rule: style == this.style ? rule : style.usualRule,
    tone: tone,
    image: style == PaperStyle.image ? (image ?? this.image) : null,
    pdf: style == PaperStyle.pdf ? pdf : null,
    raw: raw,
  );

  CanvasPaper withTone(PaperTone? tone) => CanvasPaper(
    id: id,
    left: left,
    top: top,
    size: size,
    width: width,
    height: height,
    count: count,
    style: style,
    rule: rule,
    tone: tone,
    image: image,
    pdf: pdf,
    raw: raw,
  );

  /// One empty page after the last page with something on it: pages added as [nodes] reach
  /// the last one; never removed. A PDF's pages don't grow (the PDF has the pages).
  CanvasPaper grownFor(Iterable<CanvasNode> nodes) {
    if (style == PaperStyle.pdf) return this;
    var bottom = double.negativeInfinity;
    for (final n in nodes) {
      bottom = math.max(bottom, n.frame.bottom);
    }
    if (bottom <= top) return this;
    final last = ((bottom - top) / (height + gap)).floor();
    final needed = math.min(last + 2, maxPages);
    return needed > count ? copyWith(count: needed) : this;
  }

  /// Pages around [content] (an endless canvas turned to paper): the first page's corner
  /// [margin] above and left of it, as many pages as it needs and one more.
  static CanvasPaper around(CanvasRect? content, {PaperSize size = PaperSize.a4, double margin = 48}) {
    final paper = CanvasPaper(
      size: size,
      left: content == null ? 0 : (content.left - margin).roundToDouble(),
      top: content == null ? 0 : (content.top - margin).roundToDouble(),
    );
    if (content == null) return paper;
    final last = ((content.bottom - paper.top) / (paper.height + gap)).floor();
    return paper.copyWith(count: math.min(last + 2, maxPages));
  }

  @override
  bool operator ==(Object other) =>
      other is CanvasPaper &&
      other.id == id &&
      other.left == left &&
      other.top == top &&
      other.width == width &&
      other.height == height &&
      other.count == count &&
      other.size == size &&
      other.style == style &&
      other.rule == rule &&
      other.tone == tone &&
      other.image == image &&
      other.pdf == pdf &&
      jsonEquals(other.raw, raw);

  @override
  int get hashCode => Object.hash(id, left, top, width, height, count, size, style, rule, tone, image, pdf);

  @override
  String toString() =>
      'CanvasPaper(${size.name} ${width.round()}×${height.round()}, $count pages, ${style.name})';
}

// MARK: The node

/// The pages a node holds: a `group` with a readable `noteduo.pages`; null for any other node.
CanvasPaper? paperFromJson(JsonObject json) {
  if (jsonString(json, 'type') != 'group') return null;
  final pages = jsonObject(jsonObject(json['noteduo'])?['pages']);
  if (pages == null || (jsonNumber(pages, 'v') ?? 1) > CanvasPaper.formatVersion) return null;
  final size = PaperSize.parse(jsonString(pages, 'size')) ?? PaperSize.custom;
  double? side(String key) => switch (jsonNumber(pages, key)) {
    final double v when v > 0 => v.clamp(CanvasPaper.minSide, CanvasPaper.maxSide),
    _ => null,
  };
  var w = side('w'), h = side('h');
  if (w == null || h == null) {
    final named = size == PaperSize.custom ? PaperSize.a4 : size;
    (w, h) = (named.width, named.height);
  }
  final stack = math.max(0.0, jsonNumber(json, 'height') ?? h);
  final count = ((stack + CanvasPaper.gap) / (h + CanvasPaper.gap)).round().clamp(1, CanvasPaper.maxPages);
  final style = PaperStyle.parse(jsonString(pages, 'style')) ?? PaperStyle.blank;
  final image = jsonString(pages, 'image');
  final pdf = jsonString(pages, 'pdf');
  final hasPdf = style == PaperStyle.pdf && pdf != null && pdf.isNotEmpty;
  return CanvasPaper(
    id: jsonString(json, 'id'),
    left: jsonNumber(json, 'x') ?? 0,
    top: jsonNumber(json, 'y') ?? 0,
    size: size,
    width: w,
    height: h,
    count: count,
    style: switch (style) {
      PaperStyle.image when image == null || image.isEmpty => PaperStyle.blank,
      PaperStyle.pdf when !hasPdf => PaperStyle.blank,
      _ => style,
    },
    rule: switch (jsonNumber(pages, 'rule')) {
      final mm? when mm >= 1 && mm <= 100 => mm,
      _ => null,
    },
    tone: PaperTone.parse(jsonString(pages, 'tone')),
    image: style == PaperStyle.image && image != null && image.isNotEmpty ? image : null,
    pdf: hasPdf ? pdf : null,
    raw: Map.unmodifiable(json),
  );
}

/// The node for [paper]: what was read, the setup and the stack written over it.
JsonObject paperToJson(CanvasPaper paper) {
  final out = JsonObject.of(paper.raw)
    ..['id'] = paper.id
    ..['type'] = 'group';
  if ((jsonString(out, 'label') ?? '').isEmpty) out['label'] = CanvasPaper.obsidianLabel;
  final extra = JsonObject.of(jsonObject(out['noteduo']) ?? const {});
  final pages = JsonObject.of(jsonObject(extra['pages']) ?? const {})
    ..['v'] = CanvasPaper.formatVersion
    ..['size'] = paper.size.name
    ..['w'] = paper.width.roundToDouble()
    ..['h'] = paper.height.roundToDouble();
  void put(String key, Object? value) => value == null ? pages.remove(key) : pages[key] = value;
  put('style', paper.style == PaperStyle.blank ? null : paper.style.name);
  put('rule', paper.rule);
  put('tone', paper.tone?.name);
  put('image', paper.image);
  put('pdf', paper.pdf);
  out['noteduo'] = extra..['pages'] = pages;
  final frame = paper.frame;
  out
    ..['x'] = frame.left.roundToDouble()
    ..['y'] = frame.top.roundToDouble()
    ..['width'] = frame.width.roundToDouble()
    ..['height'] = frame.height.roundToDouble();
  return out;
}

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'pdf_document.dart';
import 'pdf_layout.dart';

/// A piece of a page's drawing: the page, its level (pixels a point, a power of 2), and its
/// column and row of [PdfTiles.tile]-pixel squares; column −1 is the whole page.
typedef TileKey = ({int page, double level, int column, int row});

/// The pages' drawings for a PDF's view (docs/formats/PDF.md "Drawing the pages"), made by
/// PDFium on the PDF worker as the view needs them: a small drawing of each page in view
/// first (shown at once, scaled, while the rest comes), then the page at the zoom's level,
/// whole when small enough, else in tiles, the middle of the view first. At most two
/// drawings are being made at a time and a new view drops what the last one still wanted, so
/// a fast scroll through a long PDF doesn't queue up pages long gone. The drawings kept are
/// the latest used, up to [budget] bytes.
class PdfTiles extends ChangeNotifier {
  PdfTiles(this._document, {this.budget = 96 << 20});

  final PdfDocument _document;

  /// The most bytes of drawings kept.
  final int budget;

  static const tile = 512;

  /// A page drawn whole up to this many pixels a side.
  static const whole = 1024;

  /// The small drawing's longer side, at most.
  static const small = 640;
  static const maxLevel = 64.0, minLevel = 1 / 64;

  final _images = <TileKey, ui.Image>{}; // in the order last used
  final _making = <TileKey>{};
  var _queue = <TileKey>[];
  var _bytes = 0, _generation = 0;
  bool _disposed = false;

  /// The drawing for [key] if made (it counts as used).
  ui.Image? image(TileKey key) {
    final image = _images.remove(key);
    if (image != null) _images[key] = image;
    return image;
  }

  /// The level for [pixelsPerPoint]: the power of 2 at or above it.
  static double levelFor(double pixelsPerPoint) {
    final p = pixelsPerPoint.clamp(minLevel, maxLevel);
    return math.pow(2, (math.log(p) / math.ln2 - 1e-9).ceil()).toDouble();
  }

  /// The small drawing's level for a page of [width] × [height] points. Under [minLevel] for a page of
  /// kilometers, which a file may claim: the drawing stays small.
  static double smallLevel(double width, double height) {
    final side = math.max(width, height);
    if (side <= 0) return 1;
    return math.pow(2, (math.log(small / side) / math.ln2).floor()).toDouble().clamp(0.0, maxLevel);
  }

  /// The pixels a tile covers in the page's drawing at its level: `x, y, width, height`.
  static (int, int, int, int) pixels(TileKey key, double width, double height) {
    final w = (width * key.level).ceil(), h = (height * key.level).ceil();
    if (key.column < 0) return (0, 0, w, h);
    final x = key.column * tile, y = key.row * tile;
    return (x, y, math.min(tile, w - x), math.min(tile, h - y));
  }

  /// The keys covering [area] (page points) of a page of [width] × [height] at [level].
  static Iterable<TileKey> covering(int page, double level, double width, double height, ui.Rect area) sync* {
    final w = width * level, h = height * level;
    if (math.max(w, h) <= whole) {
      yield (page: page, level: level, column: -1, row: -1);
      return;
    }
    final last = ((w - 1) / tile).floor(), bottom = ((h - 1) / tile).floor();
    final c0 = (area.left * level / tile).floor().clamp(0, last),
        c1 = (area.right * level / tile).floor().clamp(0, last);
    final r0 = (area.top * level / tile).floor().clamp(0, bottom);
    final r1 = (area.bottom * level / tile).floor().clamp(0, bottom);
    for (var r = r0; r <= r1; r++) {
      for (var c = c0; c <= c1; c++) {
        yield (page: page, level: level, column: c, row: r);
      }
    }
  }

  /// What a view showing [seen] (view points) at [pixelsPerPoint] wants, most wanted first:
  /// the small drawings of the pages in it, the zoom's level's pieces nearest its middle,
  /// then the small drawings of the pages just above and below.
  static List<TileKey> wanted(PdfLayout layout, ui.Rect seen, double pixelsPerPoint) {
    final keys = <TileKey>[], later = <TileKey>[];
    final level = levelFor(pixelsPerPoint), middle = seen.center;
    final detail = <(double, TileKey)>[];
    for (final page in layout.pagesIn(seen)) {
      final rect = layout.pages[page], low = smallLevel(rect.width, rect.height);
      keys.add((page: page, level: low, column: -1, row: -1));
      if (level <= low) continue;
      final area = seen.intersect(rect).shift(-rect.topLeft);
      for (final key in covering(page, level, rect.width, rect.height, area)) {
        final (x, y, w, h) = pixels(key, rect.width, rect.height);
        final at = rect.topLeft + ui.Offset((x + w / 2) / level, (y + h / 2) / level);
        detail.add(((at - middle).distanceSquared, key));
      }
    }
    detail.sort((a, b) => a.$1.compareTo(b.$1));
    keys.addAll(detail.map((d) => d.$2));
    final pages = layout.pagesIn(seen).toList();
    if (pages.isNotEmpty) {
      for (final page in [pages.first - 1, pages.last + 1, pages.first - 2, pages.last + 2]) {
        if (page < 0 || page >= layout.count) continue;
        final rect = layout.pages[page];
        later.add((page: page, level: smallLevel(rect.width, rect.height), column: -1, row: -1));
      }
    }
    return keys..addAll(later);
  }

  /// The drawings a view wants now ([wanted]): what isn't made yet is made, in that order;
  /// what the last view wanted and this one doesn't is dropped.
  void want(List<TileKey> keys) {
    if (_disposed) return;
    if (_document.generation != _generation) _clear();
    _queue = [
      for (final key in keys)
        if (!_images.containsKey(key) && !_making.contains(key)) key,
    ];
    _evict(keys.toSet());
    _pump();
  }

  void _pump() {
    while (_making.length < 2 && _queue.isNotEmpty && !_disposed) {
      unawaited(_make(_queue.removeAt(0)));
    }
  }

  Future<void> _make(TileKey key) async {
    _making.add(key);
    final generation = _generation;
    try {
      if (key.page >= _document.pageCount) return;
      final (width, height) = _document.pageSize(key.page);
      final (x, y, w, h) = pixels(key, width, height);
      if (w <= 0 || h <= 0) return;
      final bytes = await _document.source.renderTile(key.page, key.level, x, y, w, h);
      if (bytes == null || _disposed || generation != _generation) return;
      final image = await _decode(bytes, w, h);
      if (_disposed || generation != _generation) {
        image.dispose();
        return;
      }
      _images.remove(key)?.dispose();
      _images[key] = image;
      _bytes += w * h * 4;
      notifyListeners();
    } on Object {
      // Not drawn: asked again by the next view.
    } finally {
      _making.remove(key);
      _pump();
    }
  }

  static Future<ui.Image> _decode(Uint8List bytes, int width, int height) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: width,
      height: height,
      pixelFormat: ui.PixelFormat.bgra8888,
    );
    try {
      final codec = await descriptor.instantiateCodec();
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
      buffer.dispose();
    }
  }

  /// Drops the least recently used drawings not in [keep] while over the budget.
  void _evict(Set<TileKey> keep) {
    if (_bytes <= budget) return;
    for (final key in [..._images.keys]) {
      if (_bytes <= budget) break;
      if (keep.contains(key)) continue;
      final image = _images.remove(key)!;
      _bytes -= image.width * image.height * 4;
      image.dispose();
    }
  }

  void _clear() {
    _generation = _document.generation;
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
    _bytes = 0;
    _queue = [];
  }

  @override
  void dispose() {
    _disposed = true;
    _clear();
    super.dispose();
  }
}

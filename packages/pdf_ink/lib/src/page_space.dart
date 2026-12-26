import 'dart:math' as math;

/// A PDF page as readers show it: its box in PDF user space ([left]…[right] across,
/// [bottom]…[top] up; the crop box within the media box) and its rotation, in quarter turns
/// clockwise (the page's `/Rotate` over 90).
final class PdfPageBox {
  const PdfPageBox(this.left, this.bottom, this.right, this.top, {this.quarterTurns = 0});

  final double left, bottom, right, top;
  final int quarterTurns;

  double get width => right - left;
  double get height => top - bottom;

  /// Its size as shown: the sides swapped by a quarter turn.
  (double, double) get shownSize => quarterTurns.isOdd ? (height, width) : (width, height);

  /// The point of user space shown at ([u], [v]) points from the shown page's top-left corner.
  (double, double) toPdf(double u, double v) => switch (quarterTurns & 3) {
    0 => (left + u, top - v),
    1 => (left + v, bottom + u),
    2 => (right - u, bottom + v),
    _ => (right - v, top - u),
  };

  /// Where the point ([x], [y]) of user space shows: points from the shown page's top-left
  /// corner ([toPdf]'s inverse).
  (double, double) fromPdf(double x, double y) => switch (quarterTurns & 3) {
    0 => (x - left, top - y),
    1 => (y - bottom, x - left),
    2 => (right - x, y - bottom),
    _ => (top - y, right - x),
  };

  @override
  String toString() => 'PdfPageBox($left, $bottom, $right, $top, ${quarterTurns * 90}°)';
}

/// A shown page fitted inside a sheet (a paper canvas's page) keeping its shape, centred, as
/// the app draws it.
final class PageFit {
  factory PageFit({
    required double sheetWidth,
    required double sheetHeight,
    required double pageWidth,
    required double pageHeight,
  }) {
    if (pageWidth <= 0 || pageHeight <= 0) return const PageFit._(1, 0, 0);
    final scale = math.min(sheetWidth / pageWidth, sheetHeight / pageHeight);
    return PageFit._(scale, (sheetWidth - pageWidth * scale) / 2, (sheetHeight - pageHeight * scale) / 2);
  }

  const PageFit._(this.scale, this.dx, this.dy);

  /// Sheet points per page point.
  final double scale;

  /// Where the page's top-left corner is on the sheet.
  final double dx, dy;

  /// The page point under ([x], [y]) on the sheet.
  (double, double) toPage(double x, double y) => ((x - dx) / scale, (y - dy) / scale);
}

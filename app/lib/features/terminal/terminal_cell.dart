import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

// The terminal's cells on whole device pixels (internal 1232: thin lines showed between them).
// xterm paints each character on its own at its cell's corner: cells 7.2 wide (Geist Mono at
// 12) put every join between them, and between rows, inside a pixel, and the two halves' edges
// left a faint seam there in box drawings (a program's frames, rules and blocks). Whole
// pixels and a font whose line glyphs fill its cell exactly join them as a terminal's do.

/// The terminal's font: JetBrains Mono (bundled), whatever the theme's: its box drawings and
/// blocks fill its cell exactly (`│` and `█` from its descent to its ascent, `─` overhanging
/// both sides), so they join; Geist Mono's stop short of its line or overrun it.
const terminalFontFamily = 'JetBrains Mono';

/// JetBrains Mono's advance (600 per 1000) and natural line height ((1020 + 300) / 1000).
const _advance = 0.6, _natural = 1.32;

/// A font size near [size] whose cells are a whole number of device pixels wide at
/// [devicePixelRatio], and the line height that makes them a whole number of pixels tall: at
/// most the font's natural one, so a line glyph reaches into its neighbours' rows rather than
/// stopping short of them (a part of a pixel left out drew a dark seam).
({double fontSize, double height}) terminalCell(double size, double devicePixelRatio) {
  final columnPixels = math.max(1, (size * _advance * devicePixelRatio).round());
  final fontSize = columnPixels / (_advance * devicePixelRatio);
  final rowPixels = math.max(1, (fontSize * _natural * devicePixelRatio).floor());
  return (fontSize: fontSize, height: rowPixels / (fontSize * devicePixelRatio));
}

/// Paints its child with its top left corner on a whole device pixel (the panel's edge,
/// dragged, falls anywhere), so the child's whole-pixel cells stay on the screen's pixels.
class PixelAligned extends SingleChildRenderObjectWidget {
  const PixelAligned({super.key, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPixelAligned(MediaQuery.devicePixelRatioOf(context));

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderPixelAligned).ratio = MediaQuery.devicePixelRatioOf(context);
}

class _RenderPixelAligned extends RenderProxyBox {
  _RenderPixelAligned(this._ratio);

  double _ratio;
  set ratio(double value) {
    if (value == _ratio) return;
    _ratio = value;
    markNeedsPaint();
  }

  /// How far the child is moved: its place on the screen to the pixel at or before it.
  Offset get _shift {
    final at = localToGlobal(Offset.zero);
    return Offset(
      (at.dx * _ratio).floorToDouble() / _ratio - at.dx,
      (at.dy * _ratio).floorToDouble() / _ratio - at.dy,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child case final child?) context.paintChild(child, offset + _shift);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    // Where it painted (less than a pixel off its place).
    final shift = _shift;
    return result.addWithPaintOffset(
      offset: shift,
      position: position,
      hitTest: (result, transformed) => child.hitTest(result, position: transformed),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final shift = _shift;
    transform.translateByDouble(shift.dx, shift.dy, 0, 1);
  }
}

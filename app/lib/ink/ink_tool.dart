import 'dart:math' as math;

import 'package:json_canvas/json_canvas.dart';

/// The board's tools (CANVAS.md §3): Select (the default), the lasso and the drawing tools;
/// a PDF's view has them too (PDF.md), its Select reads.
enum CanvasTool {
  select,

  /// Draws around cards and strokes to select them (on a PDF, strokes).
  lasso,

  /// The pen, of the type picked in its panel ([penTypes]).
  pen,

  /// The highlighter.
  marker,

  /// Lines, arrows and outlines ([InkShape]), drawn as a fineliner.
  shapes,
  eraser;

  bool get isDrawing => this != select;

  /// A tool that lays down ink (the eraser takes it away).
  bool get inks => this == pen || this == marker || this == shapes;
}

/// The eraser's kinds, in its panel (CANVAS.md §3 "Eraser"): [partial] takes away only the
/// ink it touches, cutting the strokes it crosses (the default); [stroke] takes whole strokes
/// (the Object Eraser).
enum EraserKind { partial, stroke }

/// The Pen's types, in its panel's order (CANVAS.md §2 "Pen types").
const penTypes = [InkTool.pen, InkTool.fineliner, InkTool.fountain, InkTool.brush, InkTool.pencil];

/// A pen's or the highlighter's color (null: the theme's text color) and width in points.
typedef InkStyle = ({CanvasColor? color, double width});

/// The styles a board starts with: each pen type, the highlighter and Shapes keep their own.
const InkStyle defaultPenStyle = (color: null, width: 3);
final InkStyle defaultMarkerStyle = (color: CanvasColor.preset(3), width: 20);
const InkStyle defaultShapeStyle = (color: null, width: 2);

InkStyle defaultStyleOf(InkTool tool) => switch (tool) {
  InkTool.pen => defaultPenStyle,
  InkTool.marker => defaultMarkerStyle,
  InkTool.fineliner || InkTool.pencil => (color: null, width: 2),
  InkTool.fountain => (color: null, width: 6),
  InkTool.brush => (color: null, width: 8),
};

/// The widths a tool's slider covers, in points.
typedef WidthRange = ({double min, double max});

/// The pen's and the highlighter's ranges; the defaults sit near the middle of their sliders.
const WidthRange penWidths = (min: 0.5, max: 12);
const WidthRange markerWidths = (min: 4, max: 100);

/// The slider's range for strokes of [tool] (CANVAS.md §2: the fountain pen and the brush go
/// wider; shapes use the pen's).
WidthRange widthsOf(InkTool tool) => switch (tool) {
  InkTool.marker => markerWidths,
  InkTool.fountain => (min: 1, max: 24),
  InkTool.brush => (min: 1, max: 40),
  InkTool.pen || InkTool.fineliner || InkTool.pencil => penWidths,
};

/// The width at [position] (0…1) along a slider over [range]: squared, so the thin end moves
/// finely; in steps of [step] points.
double widthAt(WidthRange range, double position, {double step = 0.5}) {
  final p = position.clamp(0.0, 1.0);
  return ((range.min + (range.max - range.min) * p * p) / step).round() * step;
}

/// Where [width] sits along a slider over [range] (the inverse of [widthAt]).
double sliderAt(WidthRange range, double width) =>
    math.sqrt(((width - range.min) / (range.max - range.min)).clamp(0.0, 1.0));

/// The highlighter's opacity over what is under it.
const highlighterOpacity = 0.38;

/// The pencil's: graphite never covers fully.
const pencilOpacity = 0.85;

/// How opaque [tool]'s ink is.
double inkOpacity(InkTool tool) => switch (tool) {
  InkTool.marker => highlighterOpacity,
  InkTool.pencil => pencilOpacity,
  _ => 1,
};

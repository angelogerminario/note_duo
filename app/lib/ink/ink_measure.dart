import 'package:json_canvas/json_canvas.dart';

import 'ink_tool.dart';

/// What pens are measured by (CANVAS.md §2 "On paper"): points on a board and a PDF, the
/// millimetres of a real pen on paper. Widths are in points in both; the defaults, the sliders'
/// ends and steps and the words differ.
enum InkMeasure {
  points,
  paper;

  static const _mm = CanvasPaper.pointsPerMm;

  /// The style [tool] starts with.
  InkStyle styleOf(InkTool tool) => switch (this) {
    points => defaultStyleOf(tool),
    paper => (
      color: defaultStyleOf(tool).color,
      width:
          _mm *
          switch (tool) {
            InkTool.pen || InkTool.pencil => 0.5,
            InkTool.fineliner => 0.4,
            InkTool.fountain => 1,
            InkTool.brush => 2,
            InkTool.marker => 5,
          },
    ),
  };

  /// The style Shapes starts with.
  InkStyle get shapeStyle => switch (this) {
    points => defaultShapeStyle,
    paper => (color: defaultShapeStyle.color, width: 0.5 * _mm),
  };

  /// The widths [tool]'s slider covers.
  WidthRange widthsOf(InkTool tool) {
    if (this == points) return _widthsOf(tool);
    final (min, max) = switch (tool) {
      InkTool.pen || InkTool.fineliner || InkTool.pencil => (0.2, 3.5),
      InkTool.fountain => (0.3, 5.0),
      InkTool.brush => (0.5, 10.0),
      InkTool.marker => (2.0, 20.0),
    };
    return (min: min * _mm, max: max * _mm);
  }

  /// [tool]'s width at [position] (0…1) along its slider.
  double widthAt(InkTool tool, double position) => _widthAt(
    widthsOf(tool),
    position,
    step: switch (this) {
      points => 0.5,
      paper => (tool == InkTool.marker ? 0.5 : 0.05) * _mm,
    },
  );

  /// [width] in words: "3 pt", "0.5 mm"; [spoken], "3 points".
  String say(double width, {bool spoken = false}) {
    final value = (this == paper ? width / _mm : width).toStringAsFixed(2);
    final unit = switch (this) {
      points => spoken ? 'points' : 'pt',
      paper => spoken ? 'millimeters' : 'mm',
    };
    return '${value.replaceFirst(RegExp(r'\.?0+$'), '')} $unit';
  }
}

// The names the enum's own methods hide.
const _widthsOf = widthsOf;
const _widthAt = widthAt;

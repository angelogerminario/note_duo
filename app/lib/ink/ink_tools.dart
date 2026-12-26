import 'package:flutter/foundation.dart';
import 'package:json_canvas/json_canvas.dart';

import 'ink_measure.dart';
import 'ink_tool.dart';

/// The drawing tools' state a board and a PDF's view each keep (CANVAS.md §3; PDF.md): the
/// tool picked, the pen's type, the shape, each one's style, and the panel open over the
/// toolbar.
mixin InkTools on ChangeNotifier {
  CanvasTool _tool = CanvasTool.select, _lastDrawing = CanvasTool.pen;
  CanvasTool? _styling;
  InkTool _penType = InkTool.pen;
  InkShape _shape = InkShape.arrow;
  EraserKind _eraser = EraserKind.partial;
  final _styles = <InkTool, InkStyle>{};
  InkStyle? _shapeStyle;
  InkMeasure _measure = InkMeasure.points;
  bool _typing = false, _disposed = false;

  /// What the pens are measured by. Another one starts their styles anew. Nobody is told: it is
  /// set as the view's document comes or changes, which redraws the view.
  InkMeasure get measure => _measure;

  set measure(InkMeasure value) {
    if (value == _measure) return;
    _measure = value;
    _styles.clear();
    _shapeStyle = null;
  }

  /// The tool picked in the toolbar.
  CanvasTool get tool => _tool;

  set tool(CanvasTool value) {
    if (value == _tool) return;
    if (value.inks) _lastDrawing = value;
    _tool = value;
    _styling = null;
    toolChanged(value);
    notifyListeners();
  }

  /// A tool was picked (before listeners hear of it): a board drops its selection.
  @protected
  void toolChanged(CanvasTool tool) {}

  /// The Pencil's double tap: the eraser, and back to the pen, highlighter or Shapes in use.
  void toggleEraser() => tool = _tool == CanvasTool.eraser ? _lastDrawing : CanvasTool.eraser;

  /// The pen, the highlighter, Shapes or the eraser whose options show in the panel over the
  /// toolbar (a tap on the picked one opens it, another closes it); null while it is closed.
  /// Another tool picked, or a touch on the page, closes it.
  CanvasTool? get styling => _styling;

  set styling(CanvasTool? value) {
    if (value == _styling) return;
    _styling = value;
    notifyListeners();
  }

  /// Closes the panel without telling the listeners (the caller does).
  @protected
  void closeStyling() => _styling = null;

  /// A field of the view's own UI has the keyboard (the pen panel's hex field): the view's
  /// keys are off meanwhile.
  bool get typing => _typing;

  set typing(bool value) {
    if (value == _typing || _disposed) return;
    _typing = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// The Pen's type (CANVAS.md §2 "Pen types"), each keeping its own style.
  InkTool get penType => _penType;

  set penType(InkTool value) {
    if (value == _penType) return;
    _penType = value;
    notifyListeners();
  }

  /// What the eraser takes: the ink it touches, or whole strokes.
  EraserKind get eraser => _eraser;

  set eraser(EraserKind value) {
    if (value == _eraser) return;
    _eraser = value;
    notifyListeners();
  }

  /// The shape the Shapes tool drags out.
  InkShape get shape => _shape;

  set shape(InkShape value) {
    if (value == _shape) return;
    _shape = value;
    notifyListeners();
  }

  /// What [tool] draws with: the pen's type, the highlighter, Shapes' even line; null for
  /// Select, the lasso and the eraser.
  InkTool? inkOf(CanvasTool tool) => switch (tool) {
    CanvasTool.pen => _penType,
    CanvasTool.marker => InkTool.marker,
    CanvasTool.shapes => InkTool.fineliner,
    CanvasTool.select || CanvasTool.lasso || CanvasTool.eraser => null,
  };

  /// [tool]'s style: the pen's type's, the highlighter's or Shapes' (the pen's for the others).
  InkStyle styleOf(CanvasTool tool) => switch (tool) {
    CanvasTool.shapes => _shapeStyle ?? _measure.shapeStyle,
    CanvasTool.marker => styleOfInk(InkTool.marker),
    _ => styleOfInk(_penType),
  };

  /// The style [ink], a pen type or the highlighter, keeps.
  InkStyle styleOfInk(InkTool ink) => _styles[ink] ?? _measure.styleOf(ink);

  void setStyle(CanvasTool tool, InkStyle style) {
    switch (tool) {
      case CanvasTool.shapes:
        _shapeStyle = style;
      case CanvasTool.marker:
        _styles[InkTool.marker] = style;
      default:
        _styles[_penType] = style;
    }
    notifyListeners();
  }
}

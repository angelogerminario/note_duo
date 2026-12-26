import 'package:duo_ui/duo_ui.dart' show DuoTokensContext, FLucideIcons;
import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import 'ink_tool.dart' show EraserKind;

// The Pen's types, the Shapes tool's kinds and the eraser's as the toolbar and the panels
// show them (CANVAS.md §2–§3; internal DESIGN's icon table).

/// A pen type's icon: also the Pen button's while it is the one in use.
IconData penTypeIcon(InkTool type) => switch (type) {
  InkTool.pen => FLucideIcons.penLine,
  InkTool.fineliner => FLucideIcons.pen,
  InkTool.fountain => FLucideIcons.penTool,
  InkTool.brush => FLucideIcons.brush,
  InkTool.pencil => FLucideIcons.pencil,
  InkTool.marker => FLucideIcons.highlighter,
};

String penTypeName(InkTool type) => switch (type) {
  InkTool.pen => 'Pen',
  InkTool.fineliner => 'Fineliner',
  InkTool.fountain => 'Fountain Pen',
  InkTool.brush => 'Brush',
  InkTool.pencil => 'Pencil',
  InkTool.marker => 'Highlighter',
};

/// A shape's icon: also the Shapes button's while it is the one picked.
IconData shapeIcon(InkShape shape) => switch (shape) {
  InkShape.line => FLucideIcons.minus,
  InkShape.arrow => FLucideIcons.moveUpRight,
  InkShape.rectangle => FLucideIcons.square,
  InkShape.ellipse => FLucideIcons.circle,
  InkShape.triangle => FLucideIcons.triangle,
};

String shapeName(InkShape shape) => switch (shape) {
  InkShape.line => 'Line',
  InkShape.arrow => 'Arrow',
  InkShape.rectangle => 'Rectangle',
  InkShape.ellipse => 'Ellipse',
  InkShape.triangle => 'Triangle',
};

IconData eraserIcon(EraserKind kind) => switch (kind) {
  EraserKind.partial => FLucideIcons.eraser,
  EraserKind.stroke => FLucideIcons.lineSquiggle,
};

String eraserName(EraserKind kind) => switch (kind) {
  EraserKind.partial => 'Eraser',
  EraserKind.stroke => 'Object Eraser',
};

/// What the eraser of [kind] does, under its panel's buttons.
String eraserHint(EraserKind kind) => switch (kind) {
  EraserKind.partial => 'Erases only what it touches',
  EraserKind.stroke => 'Erases whole strokes',
};

/// A pen's or highlighter's icon over a short line in its color (the icon's color for the
/// text color, so it shows on the lit button too).
class InkToolIcon extends StatelessWidget {
  const InkToolIcon(this.icon, this.color, {super.key, required this.opacity});

  final IconData icon;
  final Color? color;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? IconTheme.of(context).color!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon),
        Container(
          width: 14,
          height: 3,
          margin: const EdgeInsets.only(top: 2),
          decoration: BoxDecoration(
            color: ink.withValues(alpha: ink.a * opacity),
            borderRadius: BorderRadius.all(context.tokens.capsule(3)),
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/rendering.dart';

import '../model/editor_link.dart';
import 'line_painters.dart';

/// The link drawn in [line] under [global], in the line's own offsets, or null: the link whose
/// characters (a tag's pill with the room at its ends) hold the point.
EditorLink? linkInLine(PaintedLine line, Offset global) {
  final p = line.paragraph, d = line.display;
  if (p == null || d == null || d.links.isEmpty || !p.attached || !p.hasSize) return null;
  final local = p.globalToLocal(global);
  if (!(Offset.zero & p.size).contains(local)) return null;
  final at = p.getPositionForOffset(local).offset;
  // The character under the point: after the position, or before it at a line's end.
  for (final i in [at, at - 1]) {
    if (i < 0) continue;
    final boxes = p.getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1));
    if (!boxes.any((b) => b.toRect().inflate(1).contains(local))) continue;
    return d.links.where((l) => i >= d.toDisplay(l.from) && i < d.toDisplay(l.to)).lastOrNull;
  }
  return null;
}

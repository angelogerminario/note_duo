import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import '../document/canvas_document.dart';
import 'board_selection.dart';

/// Typing an arrow's label or a group's name, in a field over it (the board's part of it; the
/// field is the editing layer's `LabelField`).
mixin BoardLabels<T extends StatefulWidget> on State<T> {
  CanvasDocument get document;
  BoardState get board;
  void focusBoard();

  /// The label being typed, while [BoardState.labelEditing] is set.
  TextEditingController? labelField;

  /// Types an arrow's label or a group's name in a field over it.
  void editLabel(LabelTarget target) {
    final doc = document.doc;
    if (doc == null || !document.canEdit || document.isInteracting) return;
    final String? text;
    if (target.group) {
      if (doc.node(target.id)?.content case GroupContent(:final label)) {
        text = label;
      } else {
        return;
      }
    } else {
      final edge = doc.edge(target.id);
      if (edge == null) return;
      text = edge.label;
    }
    labelField?.dispose();
    labelField = TextEditingController(text: text ?? '');
    board
      ..selection = target.group ? CanvasSelection(nodes: {target.id}) : CanvasSelection(edges: {target.id})
      ..labelEditing = target;
  }

  /// Keeps the label typed (an empty one is removed), one undo step.
  void endLabel() {
    final target = board.labelEditing, field = labelField;
    if (target == null || field == null) return;
    final text = field.text.trim();
    board.labelEditing = null;
    labelField = null;
    WidgetsBinding.instance.addPostFrameCallback((_) => field.dispose());
    final label = text.isEmpty ? null : text;
    final id = target.id;
    final doc = document.doc;
    if (target.group) {
      if (doc?.node(id)?.content case GroupContent(label: final old) when old != label) {
        document.apply((doc) => doc.update(id, (n) => n.copyWith(content: GroupContent(label: label))));
      }
    } else if (doc?.edge(id) case final edge? when edge.label != label) {
      document.apply((doc) => doc.updateEdge(id, (e) => e.withLabel(label)));
    }
    focusBoard();
  }
}

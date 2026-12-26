import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart' show Offset;
import 'package:json_canvas/json_canvas.dart';

import 'board_pulls.dart';
import 'board_selection.dart';

// What `BoardInput` keeps about a pointer: the press, then the drag it became.

/// What a press became once it moved (or was held, or a second finger came).
sealed class BoardDrag {}

final class PanDrag extends BoardDrag {}

final class PinchDrag extends BoardDrag {}

/// A long press on a card: the press selected; moving it does nothing.
final class HeldDrag extends BoardDrag {}

/// A drag that changes the document: it began a change ended at its end (cancelled with it).
sealed class EditDrag extends BoardDrag {
  EditDrag(this.base, this.detached);

  /// The selection before the drag (back when it is cancelled).
  final CanvasSelection base;

  /// The drawing the selected strokes were taken into to be moved or resized: at the end it
  /// joins a drawing it is near (`joinNearby`).
  final String? detached;
}

final class MoveDrag extends EditDrag {
  MoveDrag(this.start, this.ids, this.box, this.others, {required CanvasSelection base, String? detached})
    : super(base, detached);
  final CanvasDoc start;
  final Set<String> ids;
  final CanvasRect box;
  final List<CanvasRect> others;
}

final class ResizeDrag extends EditDrag {
  ResizeDrag(
    this.start,
    this.id,
    this.corner,
    this.frame,
    this.others, {
    required CanvasSelection base,
    String? detached,
  }) : super(base, detached);
  final CanvasDoc start;
  final String id;
  final int corner;
  final CanvasRect frame;
  final List<CanvasRect> others;
}

final class PullDrag extends BoardDrag {
  PullDrag(this.pull);
  Pull pull;
}

final class MarqueeDrag extends BoardDrag {
  MarqueeDrag(this.from, this.base);
  final CanvasPoint from;
  final CanvasSelection base;
}

/// The pointer a drag or tap belongs to, and what was under it.
class BoardPress {
  BoardPress(this.pointer, this.kind, this.at);
  final int pointer;
  final PointerDeviceKind kind;
  final Offset at;
  CanvasHit? hit;
  int? corner;
  PullSource? pull;
  bool longPressed = false;
  bool get precise => kind != PointerDeviceKind.touch;
}

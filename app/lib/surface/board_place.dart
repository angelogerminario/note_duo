import 'dart:async';

import 'package:flutter/widgets.dart';

import '../workspace/workspace.dart' show BoardPlace;
import 'board_viewport.dart';

/// Where a view of [size] is: the canvas point at its middle and the zoom.
BoardPlace placeOf(BoardViewport viewport, Size size) {
  final middle = viewport.toWorld(size.center(Offset.zero));
  return (x: middle.dx, y: middle.dy, scale: viewport.scale);
}

/// Shows [place] in the middle of a view of [size].
void showPlace(BoardViewport viewport, BoardPlace place, Size size, {bool notify = true}) => viewport.set(
  place.scale,
  size.center(Offset.zero) - Offset(place.x, place.y) * place.scale,
  notify: notify,
);

/// Tells where the board's view is ([report], its tab's place) a moment after it stops moving,
/// and once more when the board goes away if it moved since.
class PlaceReporter {
  PlaceReporter(this.viewport, this.size, this.report) {
    viewport.addListener(_moved);
  }

  static const settle = Duration(milliseconds: 600);

  final BoardViewport viewport;
  final Size Function() size;
  final ValueChanged<BoardPlace> report;
  Timer? _timer;
  bool _moving = false;

  void _moved() {
    _moving = true;
    _timer?.cancel();
    _timer = Timer(settle, _report);
  }

  void _report() {
    final size = this.size();
    if (!_moving || size.isEmpty) return;
    _moving = false;
    report(placeOf(viewport, size));
  }

  /// Before the viewport is disposed. The last place is told right after (providers can't
  /// change while the tree is being torn down).
  void dispose() {
    viewport.removeListener(_moved);
    _timer?.cancel();
    final size = this.size();
    if (!_moving || size.isEmpty) return;
    final place = placeOf(viewport, size), report = this.report;
    scheduleMicrotask(() => report(place));
  }
}

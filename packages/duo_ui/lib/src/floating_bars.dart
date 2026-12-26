import 'dart:async';

import 'package:flutter/widgets.dart';

// Bars floating at the bottom of the window over everything (the note's toolbar, riding on the
// keyboard): menus keep clear of them as iOS's keep clear of the keyboard and its bar (else a
// menu's last items would go under them). The app's root layer (`overlays.dart`) holds the
// list; a bar puts its place in it while it shows.

/// The bars on screen, each one's box (global) by its owner.
class FloatingBars extends ChangeNotifier {
  final _boxes = <Object, Rect>{};
  var _pending = false;
  var _disposed = false;

  Iterable<Rect> get boxes => _boxes.values;

  /// [owner]'s bar at [box] (global); null: gone. Listeners hear of it a moment later (a bar
  /// goes while the tree is being torn down, when no widget may rebuild).
  void put(Object owner, Rect? box) {
    if (_boxes[owner] == box) return;
    box == null ? _boxes.remove(owner) : _boxes[owner] = box;
    if (_pending) return;
    _pending = true;
    scheduleMicrotask(() {
      _pending = false;
      if (!_disposed) notifyListeners();
    });
  }

  /// The top of the highest bar a menu opened at [anchor] keeps above: not one holding the
  /// anchor (a menu opened from the bar's own buttons goes beside it as from any button).
  double? floorFor(Rect anchor) {
    double? floor;
    for (final box in _boxes.values) {
      if (box.inflate(1).contains(anchor.center)) continue;
      if (floor == null || box.top < floor) floor = box.top;
    }
    return floor;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// The app's bars, if it has a root layer (a widget test's bare tree doesn't).
  static FloatingBars? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<FloatingBarsScope>()?.bars;
}

/// Gives [bars] to the app (the root layer's).
class FloatingBarsScope extends InheritedWidget {
  const FloatingBarsScope({super.key, required this.bars, required super.child});

  final FloatingBars bars;

  @override
  bool updateShouldNotify(FloatingBarsScope oldWidget) => bars != oldWidget.bars;
}

import 'package:duo_ui/duo_ui.dart' show FHapticFeedback;
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../workspace/workspace.dart';

/// Where a tab dragged out of its strip lands ([TabDragController]).
sealed class TabDrop {
  const TabDrop();
}

/// A new side, on the right ([right]) or the left: the page shows one side.
final class SplitDrop extends TabDrop {
  const SplitDrop({required this.right});

  final bool right;

  @override
  bool operator ==(Object other) => other is SplitDrop && other.right == right;

  @override
  int get hashCode => right.hashCode;
}

/// Side [pane], after its open tab: dropped on its page.
final class PaneDrop extends TabDrop {
  const PaneDrop(this.pane);

  final int pane;

  @override
  bool operator ==(Object other) => other is PaneDrop && other.pane == pane;

  @override
  int get hashCode => pane.hashCode;
}

/// Side [pane]'s strip, before its tab at [index] (its end at the tab count); the caret is at
/// [x] on screen.
final class StripDrop extends TabDrop {
  const StripDrop(this.pane, this.index, this.x);

  final int pane, index;
  final double x;

  @override
  bool operator ==(Object other) => other is StripDrop && other.pane == pane && other.index == index;

  @override
  int get hashCode => Object.hash(pane, index);
}

/// A strip as a drag sees it: where it is and where a tab dropped on it goes.
abstract interface class TabStripZone {
  /// The strip on screen.
  Rect get globalRect;

  /// The place in the strip for a tab dropped at [global]: before the tab at `index`, the
  /// caret at `x` on screen.
  ({int index, double x}) insertionAt(Offset global);
}

/// A tab out of its strip: [tab] from side [pane], at [index] there; [origin] is where it
/// sat on screen and [grab] where the finger holds it, from its corner.
@immutable
class TabDragging {
  const TabDragging({
    required this.tab,
    required this.pane,
    required this.index,
    required this.origin,
    required this.grab,
  });

  final WorkspaceTab tab;
  final int pane, index;
  final Rect origin;
  final Offset grab;
}

/// A tab dragged out of the tab strip, floating under the finger. A press on a tab is watched
/// ([track]); once the pointer leaves its strip by [_tearOff] it tears off: the strip's own
/// reorder is cancelled, the tab floats ([dragging], [position]) and [target] follows the
/// place under it ([zones]); a release there lands it ([onDrop]), anywhere else it flies back.
/// It joins the press's gesture arena so that, torn off, it wins it: a strip that scrolls
/// doesn't scroll under a floating tab. Only while [enabled] (the page has room for two
/// sides).
class TabDragController extends ChangeNotifier implements GestureArenaMember {
  TabDragController({required this.zones, required this.onDrop});

  /// The theme's haptics (Appearance › Haptic Feedback), set by `PaneSplit` as it builds.
  FHapticFeedback haptics = const FHapticFeedback();

  /// The place under a point on screen for a drag, or none.
  final TabDrop? Function(Offset global, TabDragging drag) zones;

  /// A tab released over a place.
  final void Function(TabDragging drag, TabDrop drop) onDrop;

  /// Whether a tab tears off at all.
  bool enabled = false;

  /// The strips, by side.
  final strips = <int, TabStripZone>{};

  /// How far past its strip the pointer goes before the tab tears off: across and along.
  static const _tearOff = (across: 24.0, along: 16.0);

  _Press? _press;

  /// The floating tab, while one floats (and while it settles after the release).
  TabDragging? get dragging => _dragging;
  TabDragging? _dragging;

  /// Where the pointer is, on screen.
  Offset get position => _position;
  Offset _position = Offset.zero;

  /// What a release would do now.
  TabDrop? get target => _target;
  TabDrop? _target;

  /// Released: landed on [target] (true) or flying back (false); null while it floats.
  bool? get landed => _landed;
  bool? _landed;

  var _disposed = false;

  /// Watches a press on [tab], at [index] in side [pane]'s strip, which sits at [origin] on
  /// screen. [onTearOff] cancels the strip's reorder; [held] tells whether the press is the
  /// strip's to move the tab (a reorder going on), so a press the arena gave to something else
  /// (a scroll, the menu's long press) doesn't tear off.
  void track(
    PointerDownEvent event, {
    required WorkspaceTab tab,
    required int pane,
    required int index,
    required Rect origin,
    required VoidCallback onTearOff,
    required bool Function() held,
  }) {
    if (!enabled || _press != null || _dragging != null) return;
    final strip = strips[pane];
    if (strip == null) return;
    final pointer = event.pointer;
    _press = _Press(
      pointer: pointer,
      drag: TabDragging(
        tab: tab,
        pane: pane,
        index: index,
        origin: origin,
        grab: event.position - origin.topLeft,
      ),
      strip: strip.globalRect,
      onTearOff: onTearOff,
      held: held,
      arena: GestureBinding.instance.gestureArena.add(pointer, this),
    );
    GestureBinding.instance.pointerRouter.addRoute(pointer, _route);
  }

  void _route(PointerEvent event) {
    final press = _press;
    if (press == null || event.pointer != press.pointer) return;
    switch (event) {
      case PointerMoveEvent():
        if (_dragging == null) {
          final r = press.strip;
          final near = Rect.fromLTRB(
            r.left - _tearOff.along,
            r.top - _tearOff.across,
            r.right + _tearOff.along,
            r.bottom + _tearOff.across,
          );
          if (!near.contains(event.position)) _tear(press, event.position);
        } else {
          _moveTo(event.position);
        }
      case PointerUpEvent():
        _release(drop: true);
      case PointerCancelEvent():
        _release(drop: false);
      default:
    }
  }

  void _tear(_Press press, Offset at) {
    if (press.rejected && !press.held()) return _stop();
    press.arena.resolve(GestureDisposition.accepted);
    press.onTearOff();
    _dragging = press.drag;
    _landed = null;
    _position = at;
    _target = zones(at, press.drag);
    haptics.lightImpact().ignore();
    notifyListeners();
  }

  void _moveTo(Offset at) {
    _position = at;
    final next = zones(at, _dragging!);
    if (next != _target) {
      _target = next;
      if (next != null) haptics.selectionClick().ignore();
    }
    notifyListeners();
  }

  void _release({required bool drop}) {
    final drag = _dragging, target = _target;
    _stop();
    if (drag == null) return;
    _landed = drop && target != null;
    notifyListeners();
    if (_landed!) onDrop(drag, target!);
  }

  /// Stops watching the press (the floating tab, if any, still settles).
  void _stop() {
    final press = _press;
    if (press == null) return;
    _press = null;
    GestureBinding.instance.pointerRouter.removeRoute(press.pointer, _route);
    press.arena.resolve(GestureDisposition.rejected);
  }

  /// The floating tab is done settling: it goes.
  void settled() {
    if (_disposed || _dragging == null || _landed == null) return;
    _dragging = null;
    _target = null;
    _landed = null;
    notifyListeners();
  }

  @override
  void acceptGesture(int pointer) {}

  @override
  void rejectGesture(int pointer) {
    if (_press case final press? when press.pointer == pointer) press.rejected = true;
  }

  @override
  void dispose() {
    _disposed = true;
    _stop();
    super.dispose();
  }
}

class _Press {
  _Press({
    required this.pointer,
    required this.drag,
    required this.strip,
    required this.onTearOff,
    required this.held,
    required this.arena,
  });

  final int pointer;
  final TabDragging drag;
  final Rect strip;
  final VoidCallback onTearOff;
  final bool Function() held;
  final GestureArenaEntry arena;

  /// The arena went to something else: a reorder (then [held]), a scroll, a long press.
  bool rejected = false;
}

/// Gives the page's strips the [TabDragController] (`PaneSplit` makes it).
class TabDrag extends InheritedWidget {
  const TabDrag({super.key, required this.controller, required super.child});

  final TabDragController controller;

  static TabDragController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TabDrag>()?.controller;

  @override
  bool updateShouldNotify(TabDrag oldWidget) => oldWidget.controller != controller;
}

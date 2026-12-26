import 'dart:async';
import 'dart:math' as math;

import 'package:duo_ui/duo_ui.dart' show FBuildContext;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import '../../ink/ink_viewport.dart';
import '../../surface/board_viewport.dart';
import '../cards/card_strip.dart';
import '../document/canvas_document.dart';
import 'board_drags.dart';
import 'board_edits.dart';
import 'board_grabs.dart';
import 'board_live.dart';
import 'board_press.dart';
import 'board_pulls.dart';
import 'board_selection.dart';

/// The board's pointer input, from raw events, no gesture arena (CANVAS.md §3; the
/// Pencil and palm rules are `InkInput`'s). Select tool:
///
/// | Input                  | Finger                       | Mouse, Pencil (precise)        |
/// |------------------------|------------------------------|--------------------------------|
/// | Tap a card / an arrow  | select it (background: none) | the same; ⇧/⌘ adds or removes  |
/// | Drag a card            | selected: move it (and the   | move it (and the selection)    |
/// |                        | selection); else pan         |                                |
/// | Drag the background    | pan                          | selection rectangle            |
/// | Long-press a card      | add it / take it out         | —                              |
/// | Long-press, then drag  | selection rectangle          | —                              |
/// | Drag a corner handle   | resize the one selected      | the same                       |
/// | Drag a side dot        | pull an arrow: onto a card connects; onto the board, a card   |
/// | Drag an arrow's end    | re-attach the selected arrow to another card or side          |
/// | Double-tap             | a text card: edit its text; an arrow: its label; the board: a |
/// |                        | new text card                                                 |
/// | Mouse over a card      | its side dots show                                            |
/// | Right click            | a card or arrow: select it; the board: the board's menu       |
/// | Long press, let go     | on the board: the board's menu                                |
/// | Two fingers            | pan and pinch (cancels a drag)                                |
/// | Trackpad, wheel        | pan; pinch or ⌘/⌃-wheel zooms around the pointer             |
class BoardInput extends StatefulWidget {
  const BoardInput({
    super.key,
    required this.viewport,
    required this.document,
    required this.board,
    required this.size,
    required this.child,
    this.enabled = true,
    this.onPressed,
    this.onDoubleTap,
    this.onTapWhileEditing,
    this.onPull,
    this.onMenu,
    this.onOpen,
    this.onTapAt,
  });

  final BoardViewport viewport;
  final CanvasDocument document;
  final BoardState board;
  final Size size;
  final Widget child;

  /// Off while a drawing tool is picked (`InkInput` takes the pointers).
  final bool enabled;

  /// A pointer went down (the board takes the keyboard).
  final VoidCallback? onPressed;

  /// A double tap: on what ([NodeHit], [EdgeHit], null for the background), where.
  final void Function(CanvasHit? hit, CanvasPoint at)? onDoubleTap;

  /// A tap anywhere but on the card or label being edited (before it selects): editing ends.
  final VoidCallback? onTapWhileEditing;

  /// An arrow was let go of ([finishPull] says what it does).
  final ValueChanged<Pull>? onPull;

  /// The board's menu at a point of the empty board: a right click there, or a long press let
  /// go of without moving.
  final ValueChanged<Offset>? onMenu;

  /// A tap on the ↗ of a card's title strip (not a selection): opens the card of that id.
  final ValueChanged<String>? onOpen;

  /// A tap (not a double tap's second): true when it was taken (an audio card's play button,
  /// a played recording's writing), before it selects anything.
  final bool Function(CanvasPoint at, {required bool precise})? onTapAt;

  @override
  State<BoardInput> createState() => _BoardInputState();
}

class _BoardInputState extends State<BoardInput> {
  /// Where each pointer pressed on the board is now.
  final Map<int, Offset> _down = {};
  BoardPress? _press;
  BoardDrag? _drag;
  Offset _last = Offset.zero;

  /// A pan's speed, for the glide after it (a paper canvas).
  late final _speed = PanVelocity((e) => ScrollConfiguration.of(context).velocityTrackerBuilder(context)(e));

  /// The press stopped the board's glide: it isn't a tap.
  bool _stopped = false;
  Timer? _longPress;

  /// The last tap, while a second one would make it a double tap.
  BoardPress? _lastTap;
  Timer? _doubleTapWindow;

  BoardViewport get _v => widget.viewport;
  CanvasDocument get _document => widget.document;
  BoardState get _board => widget.board;
  BoardEdits get _edits => BoardEdits(_document, _board);

  static const _longPressDelay = Duration(milliseconds: 500);

  /// What [local] lands on, within [tolerance] screen points; a named group's title strip too.
  /// A card showing all its text (More) is over the others, under the ink.
  CanvasHit? _hit(CanvasDoc doc, Offset local, double tolerance) {
    final at = _world(local);
    final hit = doc.hit(at, tolerance: tolerance / _v.scale, header: StripGeometry.height / _v.scale);
    if (hit is StrokeHit) return hit;
    final overflow = _board.overflow;
    for (final node in doc.nodes.reversed) {
      if (overflow.isOpen(node.id) && overflow.frameOf(node).contains(at)) return NodeHit(node.id);
    }
    return hit;
  }

  CanvasPoint _world(Offset local) {
    final w = _v.toWorld(local);
    return CanvasPoint(w.dx, w.dy);
  }

  CanvasRect get _visible {
    final r = _v.visibleWorld(widget.size);
    return CanvasRect(r.left, r.top, r.width, r.height);
  }

  static bool get _extending {
    final keys = HardwareKeyboard.instance;
    return keys.isShiftPressed || keys.isMetaPressed || keys.isControlPressed;
  }

  /// Space held: a mouse drag pans (the hand).
  static bool get spaceHeld =>
      HardwareKeyboard.instance.logicalKeysPressed.contains(LogicalKeyboardKey.space);

  @override
  void dispose() {
    _longPress?.cancel();
    _doubleTapWindow?.cancel();
    super.dispose();
  }

  // MARK: Pointers

  void _pointerDown(PointerDownEvent e) {
    if (e.kind == PointerDeviceKind.mouse && e.buttons == kSecondaryButton) {
      return _secondaryClick(e.localPosition);
    }
    if (e.kind == PointerDeviceKind.mouse && e.buttons != kPrimaryButton) return;
    if (_down.isEmpty) _stopped = _v.hold();
    if (layerTakes(_document.doc, _board, _v, e.localPosition)) return;
    _down[e.pointer] = e.localPosition;
    widget.onPressed?.call();
    if (_down.length > 1) return _toPinch();
    final press = _press = BoardPress(e.pointer, e.kind, e.localPosition);
    _last = e.localPosition;
    if (press.precise && spaceHeld) {
      _drag = PanDrag();
      return;
    }
    press.corner = _cornerAt(e.localPosition, press.precise);
    if (press.corner == null) press.pull = _pullAt(e.localPosition, press.precise);
    final doc = _document.doc;
    if (press.corner == null && press.pull == null && doc != null) {
      press.hit = _hit(doc, e.localPosition, press.precise ? 6 : 14);
    }
    if (!press.precise) _longPress = Timer(_longPressDelay, _longPressed);
  }

  void _pointerMove(PointerMoveEvent e) {
    if (!_down.containsKey(e.pointer)) return;
    if (_drag is PinchDrag) {
      _pinchMove(e);
      return _speed.add(e, _centroid(), _down.length);
    }
    _down[e.pointer] = e.localPosition;
    final press = _press;
    if (press == null || press.pointer != e.pointer) return;
    if (_drag == null) {
      if ((e.localPosition - press.at).distance < (press.precise ? 4 : 10)) return;
      _longPress?.cancel();
      _lastTap = null; // a drag between two taps makes them no double tap
      _drag = _startDrag(press);
    }
    _dragTo(press, e.localPosition);
    _last = e.localPosition;
    if (_drag is PanDrag) _speed.add(e, e.localPosition, 1);
  }

  void _pointerUp(PointerEvent e) {
    if (_down.remove(e.pointer) == null) return;
    final cancelled = e is PointerCancelEvent;
    if (_drag is PinchDrag) {
      if (_down.isEmpty) {
        _drag = null;
        _glideOn(e, cancelled: cancelled);
      }
      return;
    }
    final press = _press;
    if (press == null || press.pointer != e.pointer) return;
    _longPress?.cancel();
    _press = null;
    final drag = _drag;
    _drag = null;
    switch (drag) {
      case null when !cancelled && !press.longPressed && !_stopped:
        _tap(press);
      case PanDrag():
        _glideOn(e, cancelled: cancelled);
      case final EditDrag edit:
        _edits.end(edit, cancelled: cancelled);
      case MarqueeDrag():
        if (_board.marquee == null && !cancelled) widget.onMenu?.call(press.at);
        _board.marquee = null;
      case PullDrag(:final pull):
        _board.pull = null;
        if (!cancelled) widget.onPull?.call(pull);
      default:
    }
  }

  /// The last finger of a pan lifts: the board glides on at its speed (a paper canvas).
  void _glideOn(PointerEvent e, {required bool cancelled}) {
    final speed = _speed.end(e.timeStamp);
    if (!cancelled) _v.release(speed);
  }

  void _tap(BoardPress press) {
    if (_board.editing != null || _board.labelEditing != null) widget.onTapWhileEditing?.call();
    // A handle tapped, not dragged: what is under it (a selected card's ↗ is by its corner).
    if (press.corner != null || press.pull != null) press.hit = _hit(_document.doc!, press.at, 14);
    if (openButtonAt(_document.doc, press.hit, _world(press.at), _v.scale, press.precise) case final id?) {
      _lastTap = null;
      widget.onOpen?.call(id);
      return;
    }
    if (widget.onTapAt?.call(_world(press.at), precise: press.precise) ?? false) {
      _lastTap = null;
      return;
    }
    final last = _lastTap;
    _doubleTapWindow?.cancel();
    if (last != null && (last.at - press.at).distance < 40 && sameTarget(last.hit, press.hit)) {
      _lastTap = null;
      widget.onDoubleTap?.call(press.hit, _world(press.at));
      return;
    }
    _lastTap = press;
    _doubleTapWindow = Timer(kDoubleTapTimeout, () => _lastTap = null);
    final extending = press.precise && _extending;
    switch (press.hit) {
      case final NodeHit hit:
        _select(hit, extending: extending);
      case EdgeHit(:final id):
        _board.selectEdge(id, extending: extending);
      case null:
        if (!extending) _board.clear();
    }
  }

  /// A right click: on a card or an arrow it selects it (the toolbar's selection page is its menu); on the
  /// empty board, the board's menu.
  void _secondaryClick(Offset local) {
    final doc = _document.doc;
    if (doc == null || layerTakes(doc, _board, _v, local)) return;
    widget.onPressed?.call();
    switch (_hit(doc, local, 6)) {
      case final NodeHit hit:
        if (!_board.holds(hit)) _select(hit, extending: false);
      case EdgeHit(:final id):
        if (!_board.selection.edges.contains(id)) _board.selectEdge(id, extending: false);
      case null:
        widget.onMenu?.call(local);
    }
  }

  void _longPressed() {
    final press = _press;
    if (press == null || _drag != null) return;
    press.longPressed = true;
    unawaited(context.theme.hapticFeedback.mediumImpact());
    switch (press.hit) {
      case final NodeHit hit:
        _select(hit, extending: true);
        _drag = HeldDrag();
      case EdgeHit(:final id):
        _board.selectEdge(id, extending: true);
        _drag = HeldDrag();
      case null:
        _drag = MarqueeDrag(_world(press.at), _board.selection);
    }
  }

  /// A second finger: whatever the first one was doing is undone; both pan and pinch.
  void _toPinch() {
    _longPress?.cancel();
    switch (_drag) {
      case final EditDrag edit:
        _edits.end(edit, cancelled: true);
      case MarqueeDrag(:final base):
        _board
          ..marquee = null
          ..selection = base;
      case PullDrag():
        _board.pull = null;
      default:
    }
    _press = null;
    _drag = PinchDrag();
  }

  // MARK: Drags

  BoardDrag _startDrag(BoardPress press) {
    final doc = _document.doc;
    if (doc == null) return PanDrag();
    final editable = _document.canEdit;
    if (press.pull case final source? when editable) {
      return PullDrag(Pull(source, _world(press.at)));
    }
    if (press.corner case final corner? when editable) return _edits.resize(doc, corner, _visible);
    if (press.hit case final NodeHit hit) {
      // A finger moves only what a tap selected first: a card or a stroke selected, or inside a selected
      // group; anything else pans like the board.
      if (!press.precise) {
        if (!_board.holds(hit) && !doc.movingSet(_board.selection.nodes).contains(hit.id)) return PanDrag();
      } else if (!_board.holds(hit)) {
        _select(hit, extending: _extending);
      }
      if (!editable) return press.precise ? HeldDrag() : PanDrag();
      final copying = press.precise && HardwareKeyboard.instance.isAltPressed;
      return _edits.move(doc, _visible, copying: copying) ?? HeldDrag();
    }
    if (!press.precise) return PanDrag();
    return MarqueeDrag(_world(press.at), _extending ? _board.selection : CanvasSelection.none);
  }

  /// A card, a group or a drawing selected, or a stroke ([StrokeHit]).
  void _select(NodeHit hit, {required bool extending}) {
    if (hit case StrokeHit(:final stroke)) {
      if (_document.doc case final doc?) _board.selectStroke(doc, stroke, extending: extending);
    } else {
      _board.selectNode(hit.id, extending: extending);
    }
  }

  void _dragTo(BoardPress press, Offset local) {
    final tolerance = 7 / _v.scale;
    final d = (local - press.at) / _v.scale;
    switch (_drag) {
      case PanDrag():
        _v.panBy(local - _last);
      case final MoveDrag m:
        final r = moveBy(m.start, m.ids, m.box, d.dx, d.dy, others: m.others, tolerance: tolerance);
        _document.update(r.doc);
        _board.guides = r.guides;
      case final ResizeDrag r:
        final next = resizeBy(
          r.start,
          r.id,
          r.corner,
          r.frame,
          d.dx,
          d.dy,
          others: r.others,
          tolerance: tolerance,
        );
        _document.update(next.doc);
        _board.guides = next.guides;
      case final PullDrag p:
        final doc = _document.doc;
        if (doc == null) return;
        _board.pull = p.pull = pullTo(doc, p.pull, _world(local));
      case final MarqueeDrag m:
        final to = _world(local);
        final rect = CanvasRect.fromLTRB(
          math.min(m.from.x, to.x),
          math.min(m.from.y, to.y),
          math.max(m.from.x, to.x),
          math.max(m.from.y, to.y),
        );
        final doc = _document.doc;
        if (doc == null) return;
        final pick = doc.onPageOf(doc.pickIn(rect), m.from);
        _board
          ..marquee = rect
          ..selection = CanvasSelection(
            nodes: {...m.base.nodes, ...pick.nodes},
            edges: m.base.edges,
            strokes: {...m.base.strokes, ...pick.strokes},
          ).whole(doc);
      default:
    }
  }

  int? _cornerAt(Offset local, bool precise) =>
      _document.canEdit ? cornerAt(_document.doc, _board, _v, local, precise: precise) : null;

  PullSource? _pullAt(Offset local, bool precise) =>
      _document.canEdit ? pullAt(_document.doc, _board, _v, local, precise: precise) : null;

  void _hover(PointerHoverEvent e) {
    if (e.kind == PointerDeviceKind.mouse) _board.hovered = hoveredAt(_document.doc, _v, e.localPosition);
  }

  // MARK: Two fingers

  void _pinchMove(PointerMoveEvent e) {
    final before = _centroid(), spreadBefore = _spread(before);
    _down[e.pointer] = e.localPosition;
    final after = _centroid(), spreadAfter = _spread(after);
    _v.gesture(before, after, _down.length > 1 && spreadBefore > 0 ? spreadAfter / spreadBefore : 1);
  }

  Offset _centroid() => _down.values.reduce((a, b) => a + b) / _down.length.toDouble();

  double _spread(Offset center) =>
      _down.values.map((p) => (p - center).distance).reduce((a, b) => a + b) / _down.length;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: widget.enabled ? _pointerDown : null,
    onPointerMove: widget.enabled ? _pointerMove : null,
    onPointerUp: widget.enabled ? _pointerUp : null,
    onPointerCancel: widget.enabled ? _pointerUp : null,
    onPointerHover: widget.enabled ? _hover : null,
    child: widget.child,
  );
}

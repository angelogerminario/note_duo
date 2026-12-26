import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:json_canvas/json_canvas.dart' show FileContent, TextContent;

import '../../design/design.dart';
import '../../editor/editor.dart' show toolbarEdges;
import '../../services/services.dart';
import '../../surface/toolbar_edge.dart';
import 'board_actions.dart';
import 'canvas_settings_menu.dart';
import 'canvas_toolbar.dart';
import 'dot_grid.dart';

/// Where the canvas's toolbar sits on the board: on the edge kept on this device ([ToolbarEdge], the
/// bottom at first), [CanvasToolbar.margin] in from it and the safe area. Dragged by its bar, it
/// follows the finger, standing upright near a side (the nearest edge wins); let go, it springs onto
/// that edge, which is kept. Picked in the ⚙, it glides there. While a card is typed in or the pen's
/// hex field is, it keeps above the keyboard and the note's toolbar as before ([CanvasToolbar]); on a
/// side, it centers in the room above them.
///
/// On a phone (internal 1187) the bar has a place of its own and doesn't move: at the bottom,
/// or on the folded Duo up the camera's edge ([TopBand.cornerOf]), at its foot, in the strip
/// iOS keeps there under the status column (internal 1188 A). Its ⚙ is gone: the canvas's
/// settings are in the page's ⋯ ([BoardActions.pageMenu], internal 1201).
class CanvasToolbarDock extends ConsumerStatefulWidget {
  const CanvasToolbarDock({super.key, required this.actions});

  final BoardActions actions;

  /// A phone's place for the bar: up the camera's edge on the folded Duo, else the bottom; null
  /// in a wider window (the edge kept on this device, dragged).
  static ToolbarEdge? phoneEdge(BuildContext context) => switch (PhoneToolbarPlace.of(context)) {
    null => null,
    PhoneToolbarPlace.bottom => ToolbarEdge.bottom,
    PhoneToolbarPlace.left => ToolbarEdge.left,
    PhoneToolbarPlace.right => ToolbarEdge.right,
  };

  @override
  ConsumerState<CanvasToolbarDock> createState() => _CanvasToolbarDockState();
}

class _CanvasToolbarDockState extends ConsumerState<CanvasToolbarDock> with SingleTickerProviderStateMixin {
  late final _snap = AnimationController(vsync: this, duration: Motion.toolbar, value: 1);
  static const _spring = Motion.spring;

  /// The edge it would land on while it is dragged.
  ToolbarEdge? _dragging;

  /// The edge just picked, until the preferences say so too.
  ToolbarEdge? _placed;

  /// While dragged: where the bar's middle is from the finger, and where it is (kept on the
  /// board).
  Offset _grab = Offset.zero, _center = Offset.zero;

  final _barKey = GlobalKey();

  /// Where a glide starts, from the bar's place on its edge.
  Offset _from = Offset.zero;

  /// The room on the board for the bar (the board less its margins), as last laid out.
  Rect _room = Rect.zero;

  BoardActions get actions => widget.actions;

  @override
  void dispose() {
    actions.pageMenu?.clear(this);
    _snap.dispose();
    super.dispose();
  }

  /// The canvas's settings in a phone's ⋯ ([canvasSettingsMenu], no Toolbar Position).
  List<FItemGroupMixin> _menu(BuildContext context, BoardGrid grid) => [
    FItemGroup(
      children: [
        MenuSubmenu(
          key: const Key('canvas-settings'),
          title: 'Canvas Settings',
          icon: AppIcons.options,
          submenu: canvasSettingsMenu(
            context,
            actions: actions,
            edge: ToolbarEdge.bottom,
            onEdge: null,
            grid: grid,
            onGrid: _saveGrid,
          ),
        ),
      ],
    ),
  ];

  void _saveGrid(BoardGrid grid) =>
      unawaited(ref.read(devicePreferencesProvider.notifier).set(BoardGrid.preference, grid));

  ToolbarEdge get _saved => ref.read(ToolbarEdge.preference.provider);

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  Offset _local(Offset global) => (context.findRenderObject()! as RenderBox).globalToLocal(global);

  /// [center] moved so the whole bar stays in the room (over the board, not the header).
  Offset _kept(Offset center) {
    final box = _barKey.currentContext?.findRenderObject() as RenderBox?;
    final size = box != null && box.hasSize ? box.size : Size.zero;
    double keep(double v, double low, double high) => low > high ? (low + high) / 2 : v.clamp(low, high);
    return Offset(
      keep(center.dx, _room.left + size.width / 2, _room.right - size.width / 2),
      keep(center.dy, _room.top + size.height / 2, _room.bottom - size.height / 2),
    );
  }

  /// Keeps [edge] on this device.
  void _save(ToolbarEdge edge) =>
      unawaited(ref.read(devicePreferencesProvider.notifier).set(ToolbarEdge.preference, edge));

  /// Moves the bar to [edge] (the ⚙): it glides there.
  void _moveTo(ToolbarEdge edge) {
    final now = _placed ?? _saved;
    if (edge == now) return;
    setState(() {
      _from = _still ? Offset.zero : dockedCenter(now, _room) - dockedCenter(edge, _room);
      _placed = edge;
    });
    _snap.forward(from: 0);
    _save(edge);
  }

  void _start(DragStartDetails details) {
    actions.board.styling = null; // its panel goes while it moves
    final edge = _placed ?? _saved;
    final at = _local(details.globalPosition);
    setState(() {
      _dragging = edge;
      _center = dockedCenter(edge, _room);
      _grab = _center - at;
    });
    _snap.value = 1;
  }

  void _move(DragUpdateDetails details) {
    final at = _local(details.globalPosition);
    final size = (context.findRenderObject()! as RenderBox).size;
    final edge = nearestEdge(at, size);
    setState(() {
      // Turned upright (or back): its middle under the finger.
      if (edge.axis != _dragging?.axis) _grab = Offset.zero;
      _dragging = edge;
      _center = _kept(at + _grab);
    });
  }

  void _end([DragEndDetails? _]) {
    final edge = _dragging;
    if (edge == null) return;
    unawaited(context.theme.hapticFeedback.selectionClick());
    setState(() {
      _from = _still ? Offset.zero : _center - dockedCenter(edge, _room);
      _dragging = null;
      _placed = edge;
    });
    _snap.forward(from: 0);
    _save(edge);
  }

  /// Whether the card [id] is typed in the note editor (a text card, a note), whose toolbar
  /// then sits at the board's bottom; a web card being used has none.
  bool _typedInNote(String? id) {
    final content = id == null ? null : actions.document.doc?.node(id)?.content;
    return content is TextContent || content is FileContent;
  }

  /// How far the bar keeps up from the board's bottom on [edge], over the keyboard and a phone's
  /// toolbar on it. [margin]: what it keeps anyway.
  double _lift(ToolbarEdge edge, MediaQueryData media, double margin) {
    final board = actions.board, typed = _typedInNote(board.editing);
    final keyboard = math.max(0.0, media.viewInsets.bottom - media.padding.bottom);
    return switch (edge) {
      // While a card is edited a phone's toolbar is at the board's bottom: the bar goes 8 pt
      // over it, so Done and Delete stay in reach (with the keyboard up both are under it). The
      // pen's hex field typed in: over the keyboard.
      ToolbarEdge.bottom =>
        typed
            ? math.max(0, toolbarEdges(context).bottom + 8 - margin)
            : board.typing
            ? math.max(0.0, keyboard + 8 - margin)
            : 0,
      ToolbarEdge.top => 0,
      ToolbarEdge.left || ToolbarEdge.right =>
        typed
            ? keyboard + toolbarEdges(context).bottom
            : board.typing
            ? keyboard
            : 0,
    };
  }

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(ToolbarEdge.preference.provider);
    if (_placed == saved) _placed = null;
    final media = MediaQuery.of(context);
    final phone = CanvasToolbarDock.phoneEdge(context);
    final grid = ref.watch(BoardGrid.preference.provider);
    if (phone != null) {
      actions.pageMenu?.set(this, (context) => _menu(context, grid));
    } else {
      actions.pageMenu?.clear(this);
    }
    return LayoutBuilder(
      builder: (context, box) => ListenableBuilder(
        listenable: Listenable.merge([actions.board, actions.document, _snap]),
        builder: (context, _) {
          final edge = phone ?? _dragging ?? _placed ?? saved;
          final m = phone != null ? PhoneBar.margin : CanvasToolbar.margin;
          final safe = media.padding;
          final rail = phone != null && phone.axis == Axis.vertical;
          // The rail in the middle of the strip beside the board (the page runs under it: its
          // padding's sides are dropped, the screen's are the strip).
          final inset = rail ? PhoneToolbarPlace.of(context)!.sideInset(context) : 0.0;
          final lift = _lift(edge, media, m);
          // Under the strip of the card typed in, across the board's top in a wide window.
          final strip = _typedInNote(actions.board.editing) ? toolbarEdges(context).top : 0.0;
          final insets = EdgeInsets.fromLTRB(
            rail ? inset : m + safe.left,
            m + safe.top + strip,
            rail ? inset : m + safe.right,
            phone != null && lift == 0 ? PhoneToolbarPlace.lowInset(context) : m + safe.bottom + lift,
          );
          _room = insets.deflateRect(Offset.zero & box.biggest);
          final offset = _dragging != null
              ? _center - dockedCenter(edge, _room)
              : _from * (1 - _spring.transform(_snap.value));
          return AnimatedPadding(
            duration: Motion.toolbar,
            curve: Motion.spring,
            padding: insets,
            child: Align(
              alignment: rail ? Alignment(edge.alignment.x, 1) : edge.alignment,
              child: Transform.translate(
                offset: offset,
                child: CanvasToolbar(
                  key: _barKey,
                  actions: actions,
                  edge: edge,
                  onEdge: _moveTo,
                  grid: grid,
                  onGrid: _saveGrid,
                  phone: phone != null,
                  grip: phone != null
                      ? null
                      : (bar) => GestureDetector(
                          onPanStart: _start,
                          onPanUpdate: _move,
                          onPanEnd: _end,
                          onPanCancel: _end,
                          child: bar,
                        ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show defaultTargetPlatform, listEquals;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../workspace/workspace.dart';
import 'beside_line.dart';
import 'pane_divider.dart';
import 'tab_drag.dart';
import 'tab_drag_layer.dart';

/// How a side of the page is drawn: `focused` (its open tab and bar in the accent's tint; the
/// other side's grey, its bar without tools), and `merged`: two sides where only one fits, its strip shows both
/// sides' tabs.
typedef PaneLook = ({bool focused, bool merged});

/// The page: one side of tabs, or two side by side, a line between them that a drag moves ([PaneDivider]),
/// each side kept at least `paneMinWidth`. A tab dragged out of a strip floats ([TabDragController]): over
/// the page with one side its half shows where a new side opens (right or left), with two the other side
/// shows it would move there, over a strip a caret where it would go. A side opens and closes at once. A page
/// too narrow for two (an iPhone, the folded Duo) shows the focused side alone, its strip holding both sides'
/// tabs (`merged`): nothing closes, and the two sides come back where the page has room again. Tabs don't
/// tear off there. A press in a side focuses it. Each side keeps the safe area and the window's buttons only
/// where it meets the screen's edge. The divider dragged past a side's least width squishes it (it narrows,
/// fading); let go under half that width, it closes, its tabs joining the other side's; let go before, it
/// goes back (internal 1168).
class PaneSplit extends ConsumerStatefulWidget {
  const PaneSplit({super.key, required this.workspace, required this.pane});

  final Workspace workspace;

  /// Side `index` of [workspace].
  final Widget Function(BuildContext context, int index, PaneLook look) pane;

  @override
  ConsumerState<PaneSplit> createState() => _PaneSplitState();
}

/// A side's place, in shares of the page's width: from `left`, `width` wide.
typedef _Place = ({double left, double width});

class _PaneSplitState extends ConsumerState<PaneSplit> with SingleTickerProviderStateMixin {
  late final _drag = TabDragController(zones: _zones, onDrop: _drop)..addListener(_dragChanged);
  final _portal = OverlayPortalController();

  /// The left side's share while the divider is dragged (from 0 to 1: a side under its least
  /// width is squished).
  double? _dragShare;

  /// A squished side let go of: the divider runs on to its edge (then it closes) or back to its
  /// least width.
  late final _release = AnimationController(vsync: this, duration: Motion.move);

  /// The page's width at the last layout.
  double _width = 0;

  WorkspaceNotifier get _workspace => ref.read(workspaceProvider.notifier);

  @override
  void dispose() {
    _release.dispose();
    _drag.dispose();
    super.dispose();
  }

  void _dragChanged() {
    final floating = _drag.dragging != null;
    if (floating != _portal.isShowing) floating ? _portal.show() : _portal.hide();
  }

  /// Two sides fit: the page is wide enough, in a regular window on a screen bigger than a
  /// phone's.
  bool get _fits =>
      context.tokens.metrics.fitsTwoPanes(_width) &&
      !ShellMetrics.isCompact(MediaQuery.sizeOf(context).width) &&
      !ShellMetrics.isPhoneScreen(_screen);

  Size get _screen {
    final display = View.of(context).display;
    return display.size / display.devicePixelRatio;
  }

  bool get _duo => ShellMetrics.isDuoScreen(_screen, defaultTargetPlatform);

  /// Says whether two sides fit, after this frame (a provider can't change while widgets build).
  void _tellSides(bool fits) {
    final sides = (room: fits, tapsBeside: fits && unfoldedDuoTapsBeside && _duo);
    if (ref.read(twoSidesProvider) == sides) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(twoSidesProvider.notifier).set(sides);
    });
  }

  /// The sides on screen: both when they fit, else the focused one.
  List<int> _shown(Workspace workspace, bool fits) =>
      workspace.isSplit && fits ? const [0, 1] : [workspace.focused];

  /// The left side's share, clamped so each side keeps its least width.
  double _share(double share) {
    final room = _width - 1;
    if (room <= 0) return 0.5;
    final least = math.min(0.5, context.tokens.metrics.paneMinWidth / room);
    return share.clamp(least, 1 - least);
  }

  /// Where the sides on screen are, by id.
  Map<int, _Place> _places(Workspace workspace, bool fits) {
    final shown = _shown(workspace, fits);
    if (shown.length == 1) return {workspace.panes[shown.single].id: (left: 0, width: 1)};
    final share = _dragShare ?? _share(workspace.split);
    return {
      workspace.panes[0].id: (left: 0, width: share),
      workspace.panes[1].id: (left: share, width: 1 - share),
    };
  }

  @override
  void didUpdateWidget(PaneSplit old) {
    super.didUpdateWidget(old);
    List<int> ids(Workspace w) => [for (final i in _shown(w, _fits)) w.panes[i].id];
    if (!listEquals(ids(old.workspace), ids(widget.workspace))) _dragShare = null;
  }

  // The tab drag.

  /// The place under [global] for [drag] (see [PaneSplit]).
  TabDrop? _zones(Offset global, TabDragging drag) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final local = box.globalToLocal(global);
    if (!(Offset.zero & box.size).contains(local)) return null;
    for (final MapEntry(key: pane, value: strip) in _drag.strips.entries) {
      final r = strip.globalRect;
      if (!Rect.fromLTRB(r.left, r.top - 24, r.right, r.bottom + 24).contains(global)) continue;
      final (:index, :x) = strip.insertionAt(global);
      if (pane == drag.pane && (index == drag.index || index == drag.index + 1)) return null;
      return StripDrop(pane, index, x);
    }
    final workspace = widget.workspace;
    if (!workspace.isSplit) return SplitDrop(right: local.dx >= box.size.width / 2);
    final places = _places(workspace, true);
    final left = places[workspace.panes[0].id]!;
    final over = local.dx < left.width * box.size.width ? 0 : 1;
    return over == drag.pane ? null : PaneDrop(over);
  }

  void _drop(TabDragging drag, TabDrop drop) {
    final id = drag.tab.id;
    switch (drop) {
      case SplitDrop(:final right):
        _workspace.splitOff(id, right: right);
      case PaneDrop(:final pane):
        _workspace.moveToPane(id, pane);
      case StripDrop(:final pane, :final index) when pane == drag.pane:
        _workspace.moveTab(id, index > drag.index ? index - 1 : index);
      case StripDrop(:final pane, :final index):
        _workspace.moveToPane(id, pane, index: index);
    }
  }

  /// A drop's preview in the page: a side's sheet, inset; a strip's caret.
  Rect _previewRect(TabDrop drop) {
    final box = context.findRenderObject()! as RenderBox;
    final size = box.size;
    final inset = context.tokens.gap;
    Rect sheet(double left, double width) =>
        Rect.fromLTWH(left * size.width, 0, width * size.width, size.height).deflate(inset);
    switch (drop) {
      case SplitDrop(:final right):
        return right ? sheet(0.5, 0.5) : sheet(0, 0.5);
      case PaneDrop(:final pane):
        final place = _places(widget.workspace, true)[widget.workspace.panes[pane].id]!;
        return sheet(place.left, place.width);
      case StripDrop(:final pane, :final x):
        final strip = _drag.strips[pane]!.globalRect;
        final top = box.globalToLocal(strip.topLeft);
        final at = box.globalToLocal(Offset(x, 0)).dx;
        return Rect.fromLTWH(at - 1.5, top.dy + 6, 3, strip.height - 10);
    }
  }

  // The divider.

  /// The side a drag would close let go of now: narrower than half its least width (as a
  /// sidebar folds away).
  int? get _closing {
    final share = _dragShare;
    if (share == null || !widget.workspace.isSplit) return null;
    final room = _width - 1, half = math.min(room, context.tokens.metrics.paneMinWidth) / 2;
    if (share * room < half) return 0;
    if ((1 - share) * room < half) return 1;
    return null;
  }

  void _divided(double x) {
    if (_release.isAnimating || _width <= 1) return;
    final was = _closing;
    setState(() => _dragShare = (x / (_width - 1)).clamp(0.0, 1.0));
    if (_closing != was) context.theme.hapticFeedback.selectionClick().ignore();
  }

  void _dividerReleased() {
    final share = _dragShare;
    if (share == null || _release.isAnimating) return;
    final closing = _closing;
    // On to its edge, then closed: the other side has grown into the room by then.
    final to = closing == null ? _share(share) : closing.toDouble();
    void done() {
      if (!mounted) return;
      closing == null ? _workspace.resizeSplit(to) : _workspace.closePane(closing);
      setState(() => _dragShare = null);
    }

    if (to == share || context.motion(Motion.move) == Duration.zero) return done();
    void run() => setState(() => _dragShare = share + (to - share) * Motion.ease.transform(_release.value));
    _release.addListener(run);
    _release.forward(from: 0).whenCompleteOrCancel(() {
      _release.removeListener(run);
      done();
    });
  }

  void _dividerReset() => _workspace.resizeSplit(0.5);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _width = constraints.maxWidth;
      final fits = _fits;
      _drag.enabled = fits;
      _tellSides(fits);
      final workspace = widget.workspace;
      final shown = _shown(workspace, fits);
      final room = CaptionRoom.maybeOf(context);
      Widget side(int index, _Place place, double width) {
        final first = index == shown.first, last = index == shown.last;
        final look = (
          focused: shown.length == 1 || index == workspace.focused,
          merged: workspace.isSplit && !fits,
        );
        Widget child = MediaQuery.removePadding(
          context: context,
          removeLeft: !first,
          removeRight: !last,
          child: widget.pane(context, index, look),
        );
        if (room != null) {
          child = CaptionRoom(
            leading: first ? room.leading : 0,
            trailing: last ? room.trailing : 0,
            child: child,
          );
        }
        final minimum = math.min(width, context.tokens.metrics.paneMinWidth);
        final least = math.max(place.width * width, minimum);
        // Squished under its least width (the divider dragged past it), the side fades; under
        // half of it, about to close, more.
        final squish = minimum <= 0 ? 0.0 : (1 - place.width * width / minimum).clamp(0.0, 1.0);
        final fade = shown.length > 1 && _closing == index ? 0.35 : 1 - 0.5 * squish;
        // Only the focused side shows its toolbars, and an editor taking the keyboard there
        // focuses its side.
        child = ActiveSide(active: look.focused, onActivate: () => _workspace.focusPane(index), child: child);
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => _workspace.focusPane(index),
          child: ClipRect(
            child: OverflowBox(
              alignment: index == 0 && shown.length > 1 ? Alignment.centerRight : Alignment.centerLeft,
              minWidth: least,
              maxWidth: least,
              child: AnimatedOpacity(opacity: fade, duration: Motion.light, child: child),
            ),
          ),
        );
      }

      _drag.haptics = context.theme.hapticFeedback;
      return TabDrag(
        controller: _drag,
        child: OverlayPortal(
          controller: _portal,
          overlayChildBuilder: (context) => FloatingTabLayer(controller: _drag),
          child: Builder(
            builder: (context) {
              final places = _places(workspace, fits);
              final room = shown.length > 1 ? _width - 1 : _width;
              final divider = shown.length > 1 ? places[workspace.panes[0].id]!.width * room : null;
              return Stack(
                children: [
                  for (final index in shown)
                    if (places[workspace.panes[index].id] case final place?)
                      Positioned(
                        key: ValueKey('pane-${workspace.panes[index].id}'),
                        left: place.left * room + (index == 1 && shown.length > 1 ? 1 : 0),
                        width: place.width * room,
                        top: 0,
                        bottom: 0,
                        child: side(index, place, room),
                      ),
                  if (divider != null)
                    Positioned.fill(
                      child: PaneDivider(
                        left: divider,
                        onDrag: _divided,
                        onEnd: _dividerReleased,
                        onReset: _dividerReset,
                      ),
                    ),
                  Positioned.fill(
                    child: BesideLine(divider: divider, line: !_duo),
                  ),
                  Positioned.fill(
                    child: DropPreview(controller: _drag, rectOf: _previewRect),
                  ),
                ],
              );
            },
          ),
        ),
      );
    },
  );
}

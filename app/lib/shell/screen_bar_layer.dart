import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

import '../design/design.dart';
import 'sidebar_corner.dart';

/// The screens' bar over the shell: at the sidebar's bottom while the sidebar shows
/// ([CornerPlaces.barIn]), floating at the screen's bottom left while it is hidden
/// ([CornerPlaces.floating]), gliding between the two as the sidebar comes and goes ([open], 0
/// hidden to 1 shown; the reveal's wipe or the column's slide). One bar, so its selection and
/// its press carry over.
///
/// Floating, it rests minimized ([FloatingNavBar.minimizable]: the selected screen's circle,
/// opened by a tap or a hold), from halfway closed on.
///
/// Where the page has no room for it ([floats] false: a canvas, its own toolbar on any edge)
/// it shows only with the sidebar, sinking below the screen's bottom as the sidebar goes. A
/// page's own bar over the bottom left (the note's toolbar on a hardware keyboard:
/// [FloatingBars]) makes it sink away while it shows;
/// [away] sinks it as another side comes over the page (the phone's inspector). It never
/// fades (a half-faded bar looked wrong).
class ScreenBarLayer extends StatefulWidget {
  const ScreenBarLayer({
    super.key,
    required this.places,
    required this.sidebarWidth,
    required this.open,
    this.floats = true,
    this.away = 0,
  });

  final CornerPlaces places;

  /// The sidebar's width when it shows, from the screen's left edge.
  final double sidebarWidth;
  final double open;
  final bool floats;
  final double away;

  /// How long the bar takes to sink for a page's own bar.
  static const sink = Motion.move;

  @override
  State<ScreenBarLayer> createState() => _ScreenBarLayerState();
}

class _ScreenBarLayerState extends State<ScreenBarLayer> {
  FloatingBars? _bars;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bars = FloatingBars.of(context);
    if (bars == _bars) return;
    _bars?.removeListener(_changed);
    _bars = bars?..addListener(_changed);
  }

  @override
  void dispose() {
    _bars?.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final places = widget.places;
    final bar = places.bar!;
    final side = places.barIn(widget.sidebarWidth);
    final float = widget.floats ? places.floating : side;
    final t = widget.open.clamp(0.0, 1.0);
    final spot = (
      left: lerpDouble(float.left, side.left, t)!,
      bottom: lerpDouble(float.bottom, side.bottom, t)!,
      itemWidth: lerpDouble(float.itemWidth, side.itemWidth, t)!,
    );
    final shown = (widget.floats ? 1.0 : t) * (1 - widget.away.clamp(0.0, 1.0));
    final placed = bar.sized(spot.itemWidth, minimizable: widget.floats && t < 0.5);
    final height = MediaQuery.sizeOf(context).height;
    final floating = Rect.fromLTWH(
      float.left,
      height - float.bottom - placed.size.height,
      bar.size.width,
      placed.size.height,
    ).inflate(context.tokens.gap);
    final covered = t < 1 && (_bars?.boxes.any(floating.overlaps) ?? false);
    // Sunk all the way, it clears the screen's bottom with its shadow.
    final depth = spot.bottom + placed.size.height + context.tokens.padding * 2;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: covered ? 1 : 0),
      duration: ScreenBarLayer.sink,
      curve: Motion.ease,
      child: IgnorePointer(ignoring: shown < 0.5 || covered, child: placed),
      builder: (context, under, child) {
        final sunk = 1 - (1 - under) * shown;
        return Stack(
          children: [
            Positioned(
              key: const Key('screen-bar-slot'),
              left: spot.left,
              bottom: spot.bottom - sunk * depth,
              // Out of sight, it draws nothing.
              child: Offstage(offstage: sunk >= 1, child: child),
            ),
          ],
        );
      },
    );
  }
}

/// The page's [MediaQuery] with the floating bar's [room] at its bottom (the keyboard, over it,
/// takes it back): its lists end clear of the bar, its own bars keep over it, as they keep
/// over the home indicator.
class BarRoom extends StatelessWidget {
  const BarRoom({super.key, required this.room, required this.child});

  final double room;
  final Widget child;

  // Always the same tree: the page keeps its state as the room comes and goes.
  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bottom = math.max(media.padding.bottom, room - media.viewInsets.bottom);
    return MediaQuery(
      data: media.copyWith(padding: media.padding.copyWith(bottom: bottom)),
      child: child,
    );
  }
}

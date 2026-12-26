import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'morph_look.dart';
import 'motion.dart';

export 'morph_look.dart' show MorphLook, MorphLookNow, MorphPose, RenderMorphLook;

// The big morph: the editing toolbars' pieces and the files list's rows.
// Each piece comes out of a soft blur, springs up and follows the one before. Menus and
// panels have the light one, `light_morph.dart`, on its own so that neither changes the other.

/// The big morph's timing, as parts of the whole swap: when the first piece comes in (later than the
/// start, so the one leaving clears first), how much later each next one moves, how long one takes
/// coming in and going out, and the spring it comes in with.
abstract final class MorphTiming {
  static const enter = 0.18, stagger = 0.045, inSpan = 0.55, outSpan = 0.38;
  static const spring = SpringCurve(seconds: 0.42 * inSpan);

  /// How far [value] (0 → 1) is through the part from [start], [span] long: 0 before, 1 after.
  static double part(double value, double start, double span) =>
      span <= 0 ? (value < start ? 0 : 1) : ((value - start) / span).clamp(0.0, 1.0);
}

/// Swaps its [child] as SF Symbols swap a symbol (`.contentTransition(.symbolEffect
/// (.replace))`): the old one blurs, shrinks and fades out while the new one comes in from a
/// blur, and the box between them springs to the new size. Give each [child] its own key (a
/// page's). The [MorphItem]s inside a child move one after the other. Anything not in one doesn't
/// move at all: it stays sharp until the swap ends, then is gone. So every child needs one, over
/// all that shows (a [MorphPresence]'s too).
class MorphSwitcher extends StatelessWidget {
  const MorphSwitcher({
    super.key,
    required this.child,
    this.duration = Motion.toolbar,
    this.alignment = AlignmentDirectional.centerStart,
  });

  final Widget child;
  final Duration duration;

  /// Where the old and the new child line up (and where the box grows from).
  final AlignmentDirectional alignment;

  @override
  Widget build(BuildContext context) {
    // Reduce Motion: the child as it is (an AnimatedSize of no duration ends inside its own
    // layout, which asserts).
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    final motion = duration;
    return AnimatedSize(
      duration: motion,
      curve: SpringCurve(seconds: motion.inMilliseconds / 1000),
      alignment: alignment,
      child: AnimatedSwitcher(
        duration: motion,
        transitionBuilder: (child, animation) =>
            _MorphScope(animation: animation, enterAt: MorphTiming.enter, child: child),
        // Only the new child sizes the box: the old one leaves from where it was, over it.
        layoutBuilder: (current, previous) => Stack(
          alignment: alignment,
          clipBehavior: Clip.none,
          children: [for (final p in previous) _slot(p, leaving: true), if (current != null) _slot(current)],
        ),
        child: child,
      ),
    );
  }

  /// A child in the same widgets, keyed as it is, whether it shows or leaves (a positioned child
  /// without edges lays out as any child): the one leaving keeps its state, its scroll and its
  /// pages as it fades, not built anew.
  static Widget _slot(Widget child, {bool leaving = false}) => PositionedDirectional(
    key: child.key,
    start: leaving ? 0 : null,
    top: leaving ? 0 : null,
    bottom: leaving ? 0 : null,
    child: IgnorePointer(
      ignoring: leaving,
      child: ExcludeSemantics(excluding: leaving, child: child),
    ),
  );
}

/// Shows [child] while [visible]: its [MorphItem]s fade in with a spring, one
/// after the other, and fade and shrink away when it goes, as a [MorphSwitcher]'s pages do.
/// [child] stays built while it leaves (taking no taps), and goes once it has. With Reduce
/// Motion it just shows and goes. [makesRoom]: its height opens as it comes in and closes
/// once its pieces have mostly gone, as a tree's rows do (a sidebar section unfolding).
/// [onGone]: called once it has gone (a menu takes itself out of the overlay then).
class MorphPresence extends StatefulWidget {
  const MorphPresence({
    super.key,
    required this.visible,
    required this.child,
    this.duration = Motion.toolbar,
    this.makesRoom = false,
    this.onGone,
  });

  final bool visible;
  final Widget child;
  final Duration duration;
  final bool makesRoom;
  final VoidCallback? onGone;

  @override
  State<MorphPresence> createState() => _MorphPresenceState();
}

class _MorphPresenceState extends State<MorphPresence> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: widget.visible ? 1 : 0,
  )..addStatusListener(_statusChanged);

  void _statusChanged(AnimationStatus status) {
    setState(() {});
    if (status.isDismissed && !widget.visible) widget.onGone?.call();
  }

  /// Its room: open in the first half coming in; closing from a sixth of the way to the last
  /// sixth going (as the file tree's rows make and give back theirs).
  late final _room = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.5, curve: Curves.easeOutCubic),
    reverseCurve: const Interval(0.15, 0.85, curve: Curves.easeInOutCubic).flipped,
  );

  @override
  void didUpdateWidget(MorphPresence oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible == oldWidget.visible) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _controller.value = widget.visible ? 1 : 0;
    } else if (widget.visible) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _room.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible && _controller.isDismissed) return const SizedBox.shrink();
    final shown = IgnorePointer(
      ignoring: !widget.visible,
      child: ExcludeSemantics(
        excluding: !widget.visible,
        child: _MorphScope(animation: _controller, enterAt: 0, child: widget.child),
      ),
    );
    if (!widget.makesRoom) return shown;
    return SizeTransition(sizeFactor: _room, alignment: AlignmentDirectional.topStart, child: shown);
  }
}

class _MorphScope extends InheritedWidget {
  const _MorphScope({required this.animation, required this.enterAt, required super.child});

  final Animation<double> animation;

  /// When the first piece starts coming in: later in a swap, so the old page clears first.
  final double enterAt;

  @override
  bool updateShouldNotify(_MorphScope oldWidget) =>
      animation != oldWidget.animation || enterAt != oldWidget.enterAt;
}

/// One piece of a [MorphSwitcher]'s child (a toolbar's button) or of a [MorphPresence]'s (a toolbar's
/// capsule): it fades, scales and comes out of a blur on its own, the [index]th a little after the one
/// before. The page leaving clears out in the first part of the switch; the one coming in follows, so the two
/// never sit sharp on each other.
class MorphItem extends StatelessWidget {
  const MorphItem({
    super.key,
    required this.index,
    required this.child,
    this.scaleFrom = 0.55,
    this.alignment = Alignment.center,
  });

  final int index;
  final Widget child;

  /// Its size when it starts coming in and when it is gone (a button's 0.55; a page's more).
  final double scaleFrom;

  /// The point it shrinks to and grows from.
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_MorphScope>();
    if (scope == null) return child;
    final enterAt = scope.enterAt;
    // Going, the pieces clear out in the first part of the switch, a little after each other;
    // coming in, they follow. A piece not shown yet keeps its room: the page has its full
    // width from the first frame, the box springs straight to it.
    return MorphLook(
      animation: scope.animation,
      pose: (animation) {
        if (animation.status == AnimationStatus.reverse) {
          final start = (index * MorphTiming.stagger * 0.5).clamp(0.0, 1 - MorphTiming.outSpan);
          return (
            shown: 1 - MorphTiming.part(1 - animation.value, start, MorphTiming.outSpan),
            leaving: true,
          );
        }
        final start = (enterAt + index * MorphTiming.stagger).clamp(0.0, 1 - MorphTiming.inSpan);
        return (shown: MorphTiming.part(animation.value, start, MorphTiming.inSpan), leaving: false);
      },
      scaleFrom: scaleFrom,
      alignment: alignment,
      spring: MorphTiming.spring,
      child: child,
    );
  }
}

/// A piece that comes and goes on an [animation] of its own, 0 → 1 while it moves (a list's row as
/// its folder opens or closes), with a [MorphItem]'s look: coming in, out of a blur and
/// scaled up from [scaleFrom] about [alignment] with [spring]; going ([leaving]), it blurs, shrinks
/// and fades. It takes the part of [animation] from [start], [span] long (a list staggers its rows
/// with it). At rest (`kAlwaysCompleteAnimation`, not leaving) it costs nothing, and keeps the same
/// shape: its child keeps its state.
class MorphEntrance extends StatelessWidget {
  const MorphEntrance({
    super.key,
    required this.animation,
    required this.child,
    this.leaving = false,
    this.start = 0,
    this.span = 1,
    this.scaleFrom = 0.55,
    this.alignment = Alignment.center,
    this.spring = MorphTiming.spring,
  });

  final Animation<double> animation;
  final Widget child;
  final bool leaving;
  final double start, span, scaleFrom;
  final Alignment alignment;

  /// The spring it comes in with: one as long as its part of the animation.
  final SpringCurve spring;

  @override
  Widget build(BuildContext context) => MorphLook(
    animation: animation,
    pose: (animation) {
      final t = MorphTiming.part(animation.value, start, math.min(1, start + span) - start);
      return (shown: leaving ? 1 - t : t, leaving: leaving);
    },
    scaleFrom: scaleFrom,
    alignment: alignment,
    spring: spring,
    child: child,
  );
}

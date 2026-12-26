import 'package:flutter/widgets.dart';

import 'morph_look.dart';
import 'motion.dart';

// The light morph: menus' and panels' pages, and a menu coming and going. Whole pages move as one
// piece, faded and scaled, never blurred, so it costs the graphics chip next to nothing. The editing
// toolbars and the files list have the big one, `morph.dart`, on its own so that neither changes the other.

/// Its parts of the whole swap: the old page clears in the first [_out] of it, the next one comes in from
/// [_enter] on, [_in] long, with [_spring].
const _enter = 0.18, _in = 0.55, _out = 0.38, _spring = SpringCurve(seconds: 0.42 * _in);

/// [child] faded and scaled from [scaleFrom] about [alignment] with [animation], coming in once
/// [enterAt] of it has passed.
Widget _piece(
  Animation<double> animation, {
  required double enterAt,
  required double scaleFrom,
  required Alignment alignment,
  required Widget child,
}) => MorphLook(
  animation: animation,
  pose: (animation) => animation.status == AnimationStatus.reverse
      ? (shown: 1 - (1 - animation.value) / _out, leaving: true)
      : (shown: (animation.value - enterAt) / _in, leaving: false),
  scaleFrom: scaleFrom,
  alignment: alignment,
  spring: _spring,
  blurred: false,
  child: child,
);

/// A panel's or a menu's pages: the page leaving fades and shrinks a little; the next one fades in with a
/// spring, from the top; the panel springs to its height. Give each page its own key. A page leaving keeps
/// the full width, over the next one, and takes no taps. With Reduce Motion the page just changes.
class LightMorphPages extends StatelessWidget {
  const LightMorphPages({super.key, required this.child, this.duration = Motion.toolbar});

  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    // Reduce Motion: the page as it is (an AnimatedSize of no duration ends inside its own layout,
    // which asserts).
    if (context.reduceMotion) return child;
    return AnimatedSize(
      duration: duration,
      curve: SpringCurve(seconds: duration.inMilliseconds / 1000),
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: duration,
        transitionBuilder: (child, animation) =>
            _piece(animation, enterAt: _enter, scaleFrom: 0.94, alignment: Alignment.topCenter, child: child),
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          clipBehavior: Clip.none,
          children: [
            for (final p in previous) _slot(p, leaving: true),
            if (current != null) _slot(current, leaving: false),
          ],
        ),
        child: child,
      ),
    );
  }

  /// Whether [context] is in a page leaving (here or in a [LightMorphPages] around this one): a
  /// panel's header shows the title of the page coming in at once (`PanelTitle`).
  static bool isLeaving(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Leaving>()?.leaving ?? false;

  /// A page in the stack in the same widgets, keyed as it is, whether it shows or leaves (a
  /// [Positioned] without edges lays out as any child): it keeps its state as it goes, so a
  /// page that saves as it closes saves what was typed, not a copy's.
  static Widget _slot(Widget page, {required bool leaving}) => Positioned(
    key: page.key,
    left: leaving ? 0 : null,
    right: leaving ? 0 : null,
    top: leaving ? 0 : null,
    child: IgnorePointer(
      ignoring: leaving,
      child: ExcludeSemantics(
        excluding: leaving,
        child: Builder(
          builder: (context) => _Leaving(leaving: leaving || isLeaving(context), child: page),
        ),
      ),
    ),
  );
}

class _Leaving extends InheritedWidget {
  const _Leaving({required this.leaving, required super.child});

  final bool leaving;

  @override
  bool updateShouldNotify(_Leaving oldWidget) => leaving != oldWidget.leaving;
}

/// Shows [child] while [visible] (a menu): it fades in and springs up from [alignment], and fades and
/// shrinks back to it as it goes, taking no taps then. [onGone]: called once it has gone. With Reduce
/// Motion it just shows and goes.
class LightMorph extends StatefulWidget {
  const LightMorph({
    super.key,
    required this.visible,
    required this.child,
    this.alignment = Alignment.center,
    this.onGone,
  });

  final bool visible;
  final Widget child;
  final Alignment alignment;
  final VoidCallback? onGone;

  @override
  State<LightMorph> createState() => _LightMorphState();
}

class _LightMorphState extends State<LightMorph> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: Motion.toolbar,
    value: widget.visible ? 1 : 0,
  )..addStatusListener(_statusChanged);

  void _statusChanged(AnimationStatus status) {
    setState(() {});
    if (status.isDismissed && !widget.visible) widget.onGone?.call();
  }

  @override
  void didUpdateWidget(LightMorph oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible == oldWidget.visible) return;
    if (context.reduceMotion) {
      _controller.value = widget.visible ? 1 : 0;
    } else if (widget.visible) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible && _controller.isDismissed) return const SizedBox.shrink();
    return IgnorePointer(
      ignoring: !widget.visible,
      child: ExcludeSemantics(
        excluding: !widget.visible,
        child: _piece(
          _controller,
          enterAt: 0,
          scaleFrom: 0.55,
          alignment: widget.alignment,
          child: widget.child,
        ),
      ),
    );
  }
}

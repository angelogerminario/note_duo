import 'package:flutter/widgets.dart';

import 'motion.dart';
import 'theme_motion.dart';

/// [child] while [visible]: it fades in, growing the last bit from [alignment], over
/// [AppearContext.appear], and goes the same way over [Motion.leave], taking no
/// taps as it goes. For what comes and goes over a page (a find bar, a pill); a toolbar's
/// pieces are `MorphItem`s. Built visible it is there already, or [comes] in too. [onGone]: called
/// once it is gone.
class Appear extends StatefulWidget {
  const Appear({
    super.key,
    this.visible = true,
    this.comes = false,
    this.alignment = Alignment.center,
    this.onGone,
    required this.child,
  });

  final bool visible, comes;
  final Alignment alignment;
  final VoidCallback? onGone;
  final Widget child;

  @override
  State<Appear> createState() => _AppearState();
}

class _AppearState extends State<Appear> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this)..addStatusListener(_changed);
  late final _shown = CurvedAnimation(parent: _controller, curve: Motion.ease, reverseCurve: Curves.linear);
  late final _size = _shown.drive(Tween(begin: Motion.appearFrom, end: 1.0));
  var _placed = false;

  void _changed(AnimationStatus status) {
    if (!status.isDismissed || widget.visible) return;
    setState(() {});
    widget.onGone?.call();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller
      ..duration = context.appear
      ..reverseDuration = context.motion(Motion.leave);
    if (_placed) return;
    _placed = true;
    if (!widget.visible) return;
    widget.comes ? _go() : _controller.value = 1;
  }

  @override
  void didUpdateWidget(Appear old) {
    super.didUpdateWidget(old);
    if (widget.visible != old.visible) _go();
  }

  void _go() {
    final over = widget.visible ? _controller.duration! : _controller.reverseDuration!;
    if (over == Duration.zero) {
      _controller.value = widget.visible ? 1 : 0;
    } else {
      widget.visible ? _controller.forward() : _controller.reverse();
    }
  }

  @override
  void dispose() {
    _shown.dispose();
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
        child: FadeTransition(
          opacity: _shown,
          child: ScaleTransition(scale: _size, alignment: widget.alignment, child: widget.child),
        ),
      ),
    );
  }
}

/// [child], another one (another key) fading in over [over] in the place of the last, gone at once:
/// its room, its taps and its words are the new one's from the first frame.
class FadeNew extends StatefulWidget {
  const FadeNew({super.key, this.over = Motion.light, required this.child});

  final Duration over;
  final Widget child;

  @override
  State<FadeNew> createState() => _FadeNewState();
}

class _FadeNewState extends State<FadeNew> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, value: 1);

  @override
  void didUpdateWidget(FadeNew old) {
    super.didUpdateWidget(old);
    if (Widget.canUpdate(old.child, widget.child)) return;
    final over = context.motion(widget.over);
    if (over == Duration.zero) {
      _controller.value = 1;
    } else {
      _controller
        ..duration = over
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(opacity: _controller, child: widget.child);
}

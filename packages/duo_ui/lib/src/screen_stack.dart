import 'package:flutter/widgets.dart';

import 'motion.dart';

/// The app's screens (Notes, To-do, Calendar), one on show. The one picked glides in a little way from
/// its side ([place]) as it fades in, the one left going the other way as it fades out: two layers
/// moved and faded, nothing built or laid out again ([Motion.screen]). The one picked takes taps from
/// its first frame. Each screen is built the first time it shows and kept from then on, offstage, so
/// coming back finds it as it was (a note's scroll and caret, a sidebar's folds); only the one on show
/// takes touches, the focus and the screen reader. With Reduce Motion the screen just changes.
class ScreenStack<K extends Object> extends StatefulWidget {
  const ScreenStack({super.key, required this.current, required this.builder, this.place});

  final K current;

  /// A screen's widget; asked again at each build for every screen built so far.
  final Widget Function(BuildContext context, K screen) builder;

  /// Where a screen stands among the others (its button's place in the bar): which side it comes
  /// from. Without it they only fade.
  final int Function(K screen)? place;

  /// How far a screen glides.
  static const travel = 36.0;

  @override
  State<ScreenStack<K>> createState() => _ScreenStackState<K>();
}

class _ScreenStackState<K extends Object> extends State<ScreenStack<K>> with SingleTickerProviderStateMixin {
  /// The screens built so far, in the order they first showed.
  late final _built = <K>{widget.current};

  /// The screen going, while it does, and the side the next one comes from (1: the end).
  K? _leaving;
  int _side = 0;

  late final _t = AnimationController(vsync: this, duration: Motion.screen, value: 1)
    ..addStatusListener((status) {
      if (status.isCompleted && _leaving != null) setState(() => _leaving = null);
    });

  @override
  void didUpdateWidget(ScreenStack<K> old) {
    super.didUpdateWidget(old);
    final next = widget.current;
    if (next == old.current) return;
    _built.add(next);
    if (context.reduceMotion) {
      _leaving = null;
      _t.value = 1;
      return;
    }
    _leaving = old.current;
    _side = switch (widget.place) {
      final place? => (place(next) - place(old.current)).sign,
      null => 0,
    };
    _t.forward(from: 0);
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    // Gliding it stays off what stands beside it.
    clipBehavior: _leaving == null ? Clip.none : Clip.hardEdge,
    child: Stack(
      fit: StackFit.expand,
      children: [
        for (final screen in _built)
          _Slot(
            key: ValueKey(screen),
            shown: screen == widget.current,
            leaving: screen == _leaving,
            side: _side,
            t: _t,
            child: widget.builder(context, screen),
          ),
      ],
    ),
  );
}

/// A page that takes another's place as [ScreenStack]'s screens do, without keeping the ones before: the
/// page of a new [id] glides in from its [side] as it fades in, the one left goes the other way and is
/// gone. Without a side, and with Reduce Motion, it is there at once.
class PageGlide extends StatefulWidget {
  const PageGlide({super.key, required this.id, required this.child, this.side, this.top = 0, this.keeps});

  final Object id;
  final Widget child;

  /// Where a new page comes from: 1 the end (opened), -1 the start (gone back to), null at once.
  final int? side;

  /// How much stands over the page (its bar): the one left stays where it was when that changes.
  final double top;

  /// Whether the page [id] may still be drawn here as it leaves: not once it shows elsewhere.
  final bool Function(Object id)? keeps;

  @override
  State<PageGlide> createState() => _PageGlideState();
}

class _PageGlideState extends State<PageGlide> with SingleTickerProviderStateMixin {
  PageGlide? _leaving;
  int _side = 0;

  late final _t = AnimationController(vsync: this, duration: Motion.screen, value: 1)
    ..addStatusListener((status) {
      if (status.isCompleted && _leaving != null) setState(() => _leaving = null);
    });

  @override
  void didUpdateWidget(PageGlide old) {
    super.didUpdateWidget(old);
    if (widget.id != old.id) {
      final side = widget.side;
      if (side == null || context.reduceMotion) {
        _leaving = null;
        _t.value = 1;
      } else {
        _leaving = old;
        _side = side;
        _t.forward(from: 0);
      }
    }
    if (_leaving case final leaving? when !(widget.keeps?.call(leaving.id) ?? true)) _leaving = null;
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  Widget _slot(PageGlide page, {required bool shown}) => _Slot(
    key: ValueKey(page.id),
    shown: shown,
    leaving: !shown,
    side: _side,
    drop: page.top - widget.top,
    t: _t,
    child: page.child,
  );

  @override
  Widget build(BuildContext context) => ClipRect(
    clipBehavior: _leaving == null ? Clip.none : Clip.hardEdge,
    child: Stack(
      fit: StackFit.expand,
      children: [if (_leaving case final leaving?) _slot(leaving, shown: false), _slot(widget, shown: true)],
    ),
  );
}

/// A screen in the stack, in the same widgets whether it shows, leaves or waits offstage, so it keeps
/// its state through all three.
class _Slot extends StatelessWidget {
  const _Slot({
    super.key,
    required this.shown,
    required this.leaving,
    required this.side,
    this.drop = 0,
    required this.t,
    required this.child,
  });

  final bool shown, leaving;
  final int side;

  /// How far down it is drawn.
  final double drop;
  final Animation<double> t;
  final Widget child;

  /// The one going is out of the way first, the next one there well before it is still.
  static const _out = Interval(0, 0.4, curve: Curves.easeOut),
      _in = Interval(0.12, 0.7, curve: Curves.easeOut);

  @override
  Widget build(BuildContext context) => Offstage(
    offstage: !shown && !leaving,
    child: TickerMode(
      enabled: shown || leaving,
      child: IgnorePointer(
        ignoring: !shown,
        child: ExcludeFocus(
          excluding: !shown,
          child: ExcludeSemantics(
            excluding: !shown,
            child: AnimatedBuilder(
              animation: shown || leaving ? t : kAlwaysCompleteAnimation,
              child: RepaintBoundary(child: child),
              builder: (context, child) {
                final moved = Motion.ease.transform(t.value) - (shown ? 1 : 0);
                return Transform.translate(
                  offset: Offset(leaving || shown ? -side * ScreenStack.travel * moved : 0, drop),
                  child: Opacity(
                    opacity: leaving ? 1 - _out.transform(t.value) : (shown ? _in.transform(t.value) : 1),
                    child: child,
                  ),
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}

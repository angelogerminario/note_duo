import 'package:flutter/widgets.dart';

import 'motion.dart';

/// Which way a page comes in ([PagePush]): from the right for a page opened, from the left for one
/// gone back to; [none] shows it at once (the first page, a page refreshed, a desktop's).
enum PageMove { push, pop, none }

/// A phone's page opened and gone back from: iOS's push and pop, with the times, curves and edge of the
/// `CupertinoPageRoute` that Settings opens with (`screenRoute`), so the two move alike. A page opened
/// slides in from the screen's right edge over the one left, which drifts a third of the way
/// left under a slight dim; back, the page on top slides out to the right, uncovering the one under
/// it as it comes back from the left. Both pages are in the tree while they move, each keyed by
/// its [id]: the one leaving keeps its state (its scroll, its editor) until it is gone, and a
/// page come back to before the motion ends is the same one. Reduce Motion: the page changes at
/// once.
///
/// A swipe back ([swipe], from a phone's left edge): iOS's pop under the finger. The page gone back to
/// ([under]) shows under this one, which follows the finger; let go past half way or flicked
/// right, it slides off and [onSwiped] goes back (that page then shows at once, the same
/// one); else it slides back.
class PagePush extends StatefulWidget {
  const PagePush({
    super.key,
    required this.id,
    required this.move,
    required this.child,
    required this.color,
    this.swipe,
    this.under,
    this.onSwiped,
  });

  /// The page shown: a new one starts the motion ([move]'s way; none: at once).
  final Object id;
  final PageMove move;
  final Widget child;

  /// Behind each page while two move (they would show through each other).
  final Color color;

  /// Where a swipe back is driven from; [under] builds the page it uncovers (its id is the one
  /// this page's next [id] will be), null when there is none.
  final PageSwipe? swipe;
  final ({Object id, Widget child})? Function()? under;
  final VoidCallback? onSwiped;

  static const duration = Motion.page;

  /// How far the page under goes (of its width) and how dark it gets.
  static const parallax = 1 / 3, dim = 0.094;

  /// The page on top's motion and the one under it's, coming as going; a page let go in a swipe takes
  /// [settle] on the first.
  static const top = Curves.fastEaseInToSlowEaseOut, below = Curves.linearToEaseOut;
  static const settle = Duration(milliseconds: 350);

  @override
  State<PagePush> createState() => _PagePushState();
}

/// A swipe back driven from outside a [PagePush] (a phone's left edge): [start] as the finger
/// goes, [update] by how far it moved, [end] with its speed, or [cancel]. [first] is a swipe
/// tried before this one (a page's own step back, a [PagePush] inside the page): when it starts,
/// the finger moves it instead.
class PageSwipe {
  PageSwipe({this.first});

  final PageSwipe? Function()? first;

  _PagePushState? _push;

  /// The swipe the finger moves now: [first]'s, or null for this one's.
  PageSwipe? _taken;

  /// Starts the swipe: false while pages move or with nothing to go back to.
  bool start() {
    final inner = first?.call();
    _taken = inner != null && inner.start() ? inner : null;
    return _taken != null || (_push?._swipeStart() ?? false);
  }

  void update(double delta) => _taken != null ? _taken!.update(delta) : _push?._swipeUpdate(delta);

  void end(double velocity) => _taken != null ? _taken!.end(velocity) : _push?._swipeEnd(velocity);

  void cancel() => _taken != null ? _taken!.cancel() : _push?._swipeEnd(-double.infinity);
}

class _PagePushState extends State<PagePush> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: PagePush.duration, value: 1)
    ..addStatusListener(_settled);

  /// The page leaving, while it moves.
  ({Object id, Widget child})? _leaving;
  bool _pop = false;

  /// The page under a swipe back, while the finger moves this one and as it settles; [_swiped]
  /// once it went through (the page under comes at once).
  ({Object id, Widget child})? _under;
  bool _swiped = false;

  @override
  void initState() {
    super.initState();
    widget.swipe?._push = this;
  }

  void _settled(AnimationStatus status) {
    if (status.isCompleted && _leaving != null) setState(() => _leaving = null);
  }

  bool _swipeStart() {
    // A page nearly in can be swiped back already.
    if ((_leaving != null && _controller.value < 0.5) || _under != null) return false;
    final under = widget.under?.call();
    if (under == null || under.id == widget.id) return false;
    setState(() {
      _leaving = null;
      _under = under;
      _swiped = false;
    });
    _controller.value = 0;
    return true;
  }

  void _swipeUpdate(double delta) {
    if (_under == null || _swiped || _controller.isAnimating) return;
    final width = context.size?.width ?? 1;
    _controller.value = (_controller.value + delta / width).clamp(0.0, 1.0);
  }

  void _swipeEnd(double velocity) {
    if (_under == null || _swiped || _controller.isAnimating) return;
    final go = velocity > 300 || (velocity > -300 && _controller.value > 0.5);
    _controller.animateTo(go ? 1 : 0, duration: context.motion(PagePush.settle), curve: PagePush.top).then((
      _,
    ) {
      if (!mounted) return;
      if (!go) {
        setState(() => _under = null);
        _controller.value = 1;
        return;
      }
      _swiped = true;
      widget.onSwiped?.call();
      // Nothing came (the back was refused): this page again.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_swiped) return;
        setState(() {
          _under = null;
          _swiped = false;
        });
      });
    });
  }

  @override
  void didUpdateWidget(PagePush old) {
    super.didUpdateWidget(old);
    if (old.swipe != widget.swipe) {
      if (old.swipe?._push == this) old.swipe?._push = null;
      widget.swipe?._push = this;
    }
    if (old.id == widget.id) return;
    if (_under != null) {
      // A swipe's page come (or another page while one moved): at once, the swipe over.
      _controller.stop();
      _under = null;
      _swiped = false;
      _leaving = null;
      _controller.value = 1;
      return;
    }
    if (widget.move == PageMove.none || MediaQuery.disableAnimationsOf(context)) {
      _leaving = null;
      _controller.value = 1;
      return;
    }
    _leaving = (id: old.id, child: old.child);
    _pop = widget.move == PageMove.pop;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    if (widget.swipe?._push == this) widget.swipe?._push = null;
    _controller.dispose();
    super.dispose();
  }

  /// One page's layer: the same widgets moving and at rest (no shift, nothing painted round it), so a
  /// page keeps its state as it starts or stops moving; its own picture is only moved.
  Widget _layer(Object id, Widget child, {required bool leaving}) => KeyedSubtree(
    key: ValueKey(id),
    child: AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final swiping = _under != null;
        final moving = _leaving != null || swiping;
        final t = moving ? _controller.value : 1.0;
        final pop = swiping || _pop;
        // The page on top: the one coming (push) or the one leaving (pop).
        final onTop = leaving == pop;
        // A swipe: the finger's place, as it is; else the motion on its curve.
        final gone = swiping ? t : (onTop ? PagePush.top : PagePush.below).transform(t);
        final under = pop ? 1 - gone : gone; // of the page under: 0 in place, 1 a third away
        final shift = onTop ? (pop ? gone : 1 - gone) : -PagePush.parallax * under;
        return FractionalTranslation(
          translation: Offset(shift, 0),
          child: CustomPaint(
            painter: moving ? _Ground(widget.color, edge: onTop) : null,
            foregroundPainter: moving && !onTop ? _Dim(PagePush.dim * under) : null,
            child: child,
          ),
        );
      },
      // While a swipe moves them, neither page takes touches.
      child: RepaintBoundary(
        child: IgnorePointer(ignoring: leaving || _under != null, child: child),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final leaving = _leaving, under = _under;
    if (under != null) {
      // This page leaves under the finger, the one gone back to under it.
      return Stack(
        fit: StackFit.expand,
        children: [
          _layer(under.id, under.child, leaving: false),
          _layer(widget.id, widget.child, leaving: true),
        ],
      );
    }
    final current = _layer(widget.id, widget.child, leaving: false);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (leaving == null)
          current
        else if (_pop) ...[
          current,
          _layer(leaving.id, leaving.child, leaving: true),
        ] else ...[
          _layer(leaving.id, leaving.child, leaving: true),
          current,
        ],
      ],
    );
  }
}

/// Behind a page that moves: its [color], and on top the soft [edge] it casts to its left.
class _Ground extends CustomPainter {
  const _Ground(this.color, {required this.edge});

  final Color color;
  final bool edge;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
    if (!edge) return;
    final strip = Rect.fromLTWH(-size.width * 0.05, 0, size.width * 0.05, size.height);
    canvas.drawRect(
      strip,
      Paint()
        ..shader = const LinearGradient(colors: [Color(0x00000000), Color(0x14000000)]).createShader(strip),
    );
  }

  @override
  bool shouldRepaint(_Ground old) => old.color != color || old.edge != edge;
}

class _Dim extends CustomPainter {
  const _Dim(this.dim);

  final double dim;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawRect(Offset.zero & size, Paint()..color = Color.fromRGBO(0, 0, 0, dim));

  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_Dim old) => old.dim != dim;
}

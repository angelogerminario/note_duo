import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'floating_capsule.dart';
import 'motion.dart';
import 'tokens.dart';

/// One of a [FloatingNavBar]'s items: its icon and its name (read out).
typedef FloatingNavItem = ({Key key, IconData icon, String label});

/// A bar of screens: a solid capsule (a hairline, a soft shadow) with the
/// [items]' icons on it, the [selected] one on a light capsule that springs to the next pick. A
/// slide along the bar moves the selection under the finger and picks the item it is let go on. Its
/// items are [item] big ([itemFor] the app's size).
///
/// Where it is [minimizable] (floating over the page, the sidebar closed) it rests as a solid
/// circle at its left end with the selected item's icon, the bar springing out of it and back: a
/// tap on the circle opens the bar (a pick, a tap on the picked item or a tap anywhere else closes
/// it again); a hold ([holdDelay]) opens it under the finger, the selection follows the finger
/// along it and letting go picks the item under it (let go where it started, the bar stays open).
/// Beside the circle, touches reach the page.
class FloatingNavBar extends StatefulWidget {
  const FloatingNavBar({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelect,
    required this.item,
    this.minimizable = false,
    this.onReselect,
  });

  final List<FloatingNavItem> items;
  final int selected;
  final ValueChanged<int> onSelect;
  final Size item;
  final bool minimizable;

  /// A tap on the item already selected (a phone's Notes, back to Home).
  final VoidCallback? onReselect;

  /// The press of its items and of a solid button beside it (a phone's ☰): a deep dip and a
  /// springy return, as the app's toolbar buttons (`toolbar_parts.dart`).
  static final press = FTappableStyleDelta.delta(
    motion: FTappableMotionDelta.delta(
      bounceTween: const FImmutableTween(begin: 1.0, end: 0.82),
      bounceFloor: () => null,
      bounceUpDuration: Motion.bounce,
      bounceUpCurve: Motion.bounceUp,
    ),
  );

  /// The minimized circle.
  static const circleKey = Key('nav-circle');

  /// How long a press on the circle holds before the bar opens under the finger.
  static const holdDelay = Duration(milliseconds: 300);

  /// How long the bar stays open after a pick, the selection landing on it, before it closes.
  static const closeDelay = Duration(milliseconds: 250);

  /// An item at the app's [scaling] (`SizeScale`): 70 × 52.5 with touch sizes (the bar of three
  /// 218 × 60.5, as tall as iOS's own); 56 × 42 at a scaling of 1.
  static Size itemFor(double scaling) => Size(56 * scaling, 42 * scaling);

  /// The narrowest an item gets where the bar has little room ([sized]).
  static const minItemWidth = 40.0;

  /// The bar's inset around its items.
  static const _padding = 4.0;

  /// The bar of [count] items [item] big.
  static Size sizeOf(Size item, int count) =>
      Size(item.width * count + _padding * 2, item.height + _padding * 2);

  /// Its own size (open).
  Size get size => sizeOf(item, items.length);

  /// The same bar, its items [width] wide, [minimizable] or not.
  FloatingNavBar sized(double width, {bool? minimizable}) => FloatingNavBar(
    key: key,
    items: items,
    selected: selected,
    onSelect: onSelect,
    item: Size(width, item.height),
    minimizable: minimizable ?? this.minimizable,
    onReselect: onReselect,
  );

  /// The item width that fits the bar in [width] (at most [item]'s, at least [minItemWidth]).
  double itemWidthFor(double width) =>
      ((width - _padding * 2) / items.length).clamp(minItemWidth, item.width).toDouble();

  @override
  State<FloatingNavBar> createState() => _FloatingNavBarState();
}

class _FloatingNavBarState extends State<FloatingNavBar> {
  /// Opened from the circle (a tap or a hold).
  bool _open = false;

  /// A hold on the circle: where it began (null when none).
  Offset? _holdFrom;

  /// A finger sliding along the bar (a hold that has moved, or a drag): where it is.
  double? _finger;

  Timer? _closing;

  bool get _minimized => widget.minimizable && !_open;

  int? get _sliding => switch (_finger) {
    final x? => _itemAt(x),
    null => null,
  };

  @override
  void didUpdateWidget(FloatingNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.minimizable) _reset();
  }

  @override
  void dispose() {
    _closing?.cancel();
    super.dispose();
  }

  void _reset() {
    _closing?.cancel();
    _open = false;
    _holdFrom = null;
    _finger = null;
  }

  void _close() {
    if (mounted) setState(_reset);
  }

  /// Opened from the circle, closes once the selection has landed on the pick.
  void _closeSoon() {
    if (!_open) return;
    _closing?.cancel();
    _closing = Timer(FloatingNavBar.closeDelay, _close);
  }

  int _itemAt(double x) =>
      ((x - FloatingNavBar._padding) / widget.item.width).floor().clamp(0, widget.items.length - 1);

  Rect _itemRect(double index) =>
      Offset(FloatingNavBar._padding + widget.item.width * index, FloatingNavBar._padding) & widget.item;

  void _pick(int index) {
    if (index != widget.selected) {
      widget.onSelect(index);
    } else if (!_open) {
      widget.onReselect?.call();
    }
    _closeSoon();
  }

  void _openFromCircle() {
    _closing?.cancel();
    setState(() => _open = true);
  }

  void _slideTo(double x) {
    final before = _sliding;
    setState(() => _finger = x);
    if (before != null && _sliding != before) context.theme.hapticFeedback.selectionClick().ignore();
  }

  void _slideEnd() {
    final pick = _sliding;
    setState(() {
      _holdFrom = null;
      _finger = null;
    });
    if (pick != null) _pick(pick);
  }

  void _holdStart(LongPressStartDetails details) {
    context.theme.hapticFeedback.selectionClick().ignore();
    _closing?.cancel();
    setState(() {
      _open = true;
      _holdFrom = details.localPosition;
      _finger = null;
    });
  }

  void _holdMove(LongPressMoveUpdateDetails details) {
    final from = _holdFrom;
    if (from == null) return;
    if (_finger == null && (details.localPosition - from).distance < kTouchSlop) return;
    _slideTo(details.localPosition.dx);
  }

  void _cancelSlide() {
    if (_holdFrom != null || _finger != null) {
      setState(() {
        _holdFrom = null;
        _finger = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final minimized = _minimized;
    final holding = _holdFrom != null;
    return SizedBox.fromSize(
      size: size,
      child: TapRegion(
        onTapOutside: (_) {
          if (_open && !holding) _close();
        },
        child: Listener(
          onPointerCancel: (_) => _cancelSlide(),
          child: RawGestureDetector(
            // The items are what a screen reader stops at.
            excludeFromSemantics: true,
            gestures: {
              // The circle holds; the open bar slides.
              if (minimized || holding)
                LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                  () => LongPressGestureRecognizer(duration: FloatingNavBar.holdDelay, debugOwner: this),
                  (hold) => hold
                    ..onLongPressStart = _holdStart
                    ..onLongPressMoveUpdate = _holdMove
                    ..onLongPressEnd = ((_) => _slideEnd()),
                )
              else
                HorizontalDragGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<HorizontalDragGestureRecognizer>(
                      () => HorizontalDragGestureRecognizer(debugOwner: this),
                      (drag) => drag
                        ..onStart = ((d) => _slideTo(d.localPosition.dx))
                        ..onUpdate = ((d) => _slideTo(d.localPosition.dx))
                        ..onEnd = ((_) => _slideEnd())
                        ..onCancel = _cancelSlide,
                    ),
            },
            // The capsule springs out of the circle and back (iOS 26's minimized tab bar).
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: minimized ? 0 : 1),
              duration: context.motion(Motion.toolbar),
              curve: Motion.spring,
              builder: (context, t, _) => _morph(context, t, minimized),
            ),
          ),
        ),
      ),
    );
  }

  /// The capsule [t] open (0: the circle; a hair past 1 as it springs open).
  Widget _morph(BuildContext context, double t, bool minimized) {
    final colors = context.theme.colors;
    final size = widget.size;
    final shown = t.clamp(0.0, 1.0);
    final circle = widget.items[widget.selected];
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: math.max(lerpDouble(size.height, size.width, t)!, size.height),
          child: FloatingCapsule(
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  width: size.width,
                  height: size.height,
                  child: Offstage(
                    offstage: minimized && shown == 0,
                    child: IgnorePointer(
                      ignoring: minimized,
                      child: Opacity(opacity: ((shown - 0.2) / 0.8).clamp(0.0, 1.0), child: _row(context)),
                    ),
                  ),
                ),
                if (minimized || shown < 1)
                  Positioned(
                    left: 0,
                    top: 0,
                    width: size.height,
                    height: size.height,
                    child: IgnorePointer(
                      ignoring: !minimized,
                      child: FTappable(
                        key: minimized ? FloatingNavBar.circleKey : null,
                        style: FloatingNavBar.press,
                        semanticsLabel: circle.label,
                        onPress: _openFromCircle,
                        child: Center(
                          child: Opacity(
                            opacity: (1 - shown * 3).clamp(0.0, 1.0),
                            child: Icon(circle.icon, size: _iconSize, color: colors.primary),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  double get _iconSize => widget.item.height >= 48 ? 22 : 19;

  /// The selection's corners, concentric with the capsule's (its radius less the padding).
  Radius _selectedRadius(BuildContext context) =>
      Radius.circular(math.max(0, context.tokens.capsule(widget.size.height).x - FloatingNavBar._padding));

  /// The items on the open capsule, the selection under them (under a sliding finger, at it).
  Widget _row(BuildContext context) {
    final colors = context.theme.colors;
    final dark = colors.brightness == Brightness.dark;
    final count = widget.items.length;
    final finger = _finger;
    final on = _sliding ?? widget.selected;
    final at = finger == null
        ? widget.selected.toDouble()
        : ((finger - FloatingNavBar._padding) / widget.item.width - 0.5).clamp(0.0, count - 1.0);
    return Stack(
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(end: at),
          duration: context.motion(finger != null ? Motion.light : Motion.slide),
          curve: finger != null ? Curves.easeOut : Motion.slideSpring,
          builder: (context, x, _) => Positioned.fromRect(
            rect: _itemRect(x),
            child: DecoratedBox(
              key: const Key('nav-bar-selected'),
              decoration: ShapeDecoration(
                color: colors.foreground.withValues(alpha: (dark ? 0.16 : 0.09) * (finger != null ? 1.5 : 1)),
                shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.all(_selectedRadius(context))),
              ),
            ),
          ),
        ),
        for (final (i, it) in widget.items.indexed)
          Positioned.fromRect(
            rect: _itemRect(i.toDouble()),
            child: _NavButton(item: it, size: _iconSize, on: i == on, onPress: () => _pick(i)),
          ),
      ],
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.item, required this.size, required this.on, required this.onPress});

  final FloatingNavItem item;
  final double size;
  final bool on;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return FTappable(
      key: item.key,
      style: FloatingNavBar.press,
      semanticsLabel: item.label,
      selected: on,
      onPress: onPress,
      child: Center(
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: on ? colors.primary : colors.foreground.withValues(alpha: 0.78)),
          duration: context.motion(Motion.light),
          builder: (context, color, _) => Icon(item.icon, size: size, color: color),
        ),
      ),
    );
  }
}

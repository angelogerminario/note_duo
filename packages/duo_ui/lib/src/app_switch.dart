import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show BoxHitTestResult, PaintingContext, RenderProxyBox;
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'motion.dart';
import 'text_styles.dart';
import 'theme_motion.dart';
import 'tokens.dart';
import 'touch.dart';

/// The app's switch. forui's `FSwitch` is iOS's own (Cupertino's 51 × 31 capsule: too thick beside
/// forui's controls, deaf to the theme's corners, its own haptics past the theme's); this one is
/// shadcn's size (36 × 20 × the size scale), its corners the theme's ([DuoTokens.capsule]: a
/// capsule by default, square with Corners None), the colours shadcn's (the primary on, the border
/// off). A tap or a drag across flips it, the thumb stretching while held, with a light tap back
/// (the theme's haptics: Haptic Feedback off silences it). A [label] after it flips it too. On a
/// touch screen it takes 44 points of height, to hit, unless it sits in a row a tap anywhere on
/// flips ([inRow]).
class AppSwitch extends StatefulWidget {
  const AppSwitch({
    super.key,
    required this.value,
    this.onChange,
    this.enabled = true,
    this.label,
    this.semanticsLabel,
    this.inRow = false,
  });

  /// In a row that is its target (a Settings row, `SettingsSwitch`): it takes no height in the row,
  /// centred on it, so the row is as tall as one of text, as iOS's.
  final bool inRow;

  final bool value;
  final ValueChanged<bool>? onChange;
  final bool enabled;

  /// A label after the switch (a tap on it flips the switch).
  final Widget? label;

  /// What a screen reader says without a [label].
  final String? semanticsLabel;

  static const _track = Size(36, 20);
  static const _inset = 2.0;
  static const _stretch = 4.0;

  @override
  State<AppSwitch> createState() => _AppSwitchState();
}

class _AppSwitchState extends State<AppSwitch> {
  /// How far on the thumb is (0 off, 1 on) while dragged; null otherwise.
  double? _drag;
  var _pressed = false;
  var _focused = false;

  bool get _live => widget.enabled && widget.onChange != null;

  bool get _rtl => Directionality.of(context) == TextDirection.rtl;

  void _set(bool value) {
    if (!_live || value == widget.value) return;
    unawaited(context.theme.hapticFeedback.lightImpact());
    widget.onChange!(value);
  }

  void _press(bool down) {
    if (_live && _pressed != down) setState(() => _pressed = down);
  }

  void _dragBy(double dx, double travel) {
    if (!_live || travel <= 0) return;
    final at = _drag ?? (widget.value ? 1.0 : 0.0);
    setState(() {
      _pressed = true;
      _drag = (at + (_rtl ? -dx : dx) / travel).clamp(0.0, 1.0);
    });
  }

  void _dragEnd(double velocity) {
    final at = _drag;
    if (at == null) return;
    final v = _rtl ? -velocity : velocity;
    setState(() {
      _drag = null;
      _pressed = false;
    });
    _set(v.abs() > 300 ? v > 0 : at > 0.5);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final tokens = context.tokens;
    final dark = colors.brightness == Brightness.dark;
    final s = tokens.scaling;
    final track = AppSwitch._track * s;
    final inset = AppSwitch._inset * s;
    final thumb = track.height - inset * 2;
    final width = thumb + (_pressed ? AppSwitch._stretch * s : 0);
    final travel = track.width - inset * 2 - width;
    final at = _drag ?? (widget.value ? 1.0 : 0.0);
    final on = at > 0.5;
    final left = inset + (_rtl ? 1 - at : at) * travel;
    final duration = _drag != null ? Duration.zero : context.appear;
    final trackRadius = tokens.capsule(track.height);
    final off = tokens.ui.input;

    final box = FFocusedOutline(
      focused: _focused,
      style: .delta(borderRadius: BorderRadius.all(trackRadius)),
      child: SizedBox.fromSize(
        size: track,
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedContainer(
                duration: context.appear,
                decoration: ShapeDecoration(
                  // Off: shadcn/ui's input colour (`bg-input`, `dark:bg-input/80`).
                  color: on ? colors.primary : (dark ? off.withValues(alpha: off.a * 0.8) : off),
                  shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.all(trackRadius)),
                ),
              ),
            ),
            AnimatedPositioned(
              duration: duration,
              curve: Motion.ease,
              left: left,
              top: inset,
              width: width,
              height: thumb,
              child: AnimatedContainer(
                duration: context.appear,
                decoration: ShapeDecoration(
                  color: dark ? (on ? colors.primaryForeground : colors.foreground) : colors.background,
                  shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.all(tokens.capsule(thumb))),
                  shadows: [
                    BoxShadow(
                      color: const Color(0xff000000).withValues(alpha: 0.15),
                      blurRadius: 2 * s,
                      offset: Offset(0, s),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final touch = context.isTouch;
    final label = widget.label;
    final control = MergeSemantics(
      child: Semantics(
        container: true,
        toggled: widget.value,
        enabled: _live,
        label: label == null ? widget.semanticsLabel : null,
        onTap: _live ? () => _set(!widget.value) : null,
        child: FocusableActionDetector(
          enabled: _live,
          mouseCursor: _live ? SystemMouseCursors.click : MouseCursor.defer,
          onShowFocusHighlight: (focused) => setState(() => _focused = focused),
          actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _set(!widget.value))},
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapDown: (_) => _press(true),
            onTapUp: (_) => _press(false),
            onTapCancel: () => _press(false),
            onTap: () => _set(!widget.value),
            onHorizontalDragUpdate: (d) => _dragBy(d.primaryDelta ?? 0, travel),
            onHorizontalDragEnd: (d) => _dragEnd(d.primaryVelocity ?? 0),
            onHorizontalDragCancel: () => _dragEnd(0),
            child: Opacity(
              opacity: widget.enabled ? 1 : 0.5,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: touch && !widget.inRow ? math.max(44, track.height) : track.height,
                ),
                child: Align(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: label == null
                      ? box
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: tokens.gap * 1.5,
                          children: [
                            box,
                            Flexible(
                              child: DefaultTextStyle.merge(style: context.text.sm, child: label),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return widget.inRow ? _NoHeight(child: control) : control;
  }
}

/// Its child at the child's own size, centred on a line of no height: the row it sits in takes
/// its height from the rest, the child painted and hit where it shows ([AppSwitch.inRow]).
class _NoHeight extends SingleChildRenderObjectWidget {
  const _NoHeight({required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderNoHeight();
}

class _RenderNoHeight extends RenderProxyBox {
  Offset get _shift => Offset(0, -(child?.size.height ?? 0) / 2);

  @override
  void performLayout() {
    final child = this.child!..layout(constraints.loosen(), parentUsesSize: true);
    size = constraints.constrain(Size(child.size.width, 0));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(Size(child!.getDryLayout(constraints.loosen()).width, 0));

  @override
  double computeMinIntrinsicHeight(double width) => 0;

  @override
  double computeMaxIntrinsicHeight(double width) => 0;

  @override
  void paint(PaintingContext context, Offset offset) => context.paintChild(child!, offset + _shift);

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) => result.addWithPaintOffset(
    offset: _shift,
    position: position,
    hitTest: (result, position) => child!.hitTest(result, position: position),
  );

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.translateByDouble(_shift.dx, _shift.dy, 0, 1);
}

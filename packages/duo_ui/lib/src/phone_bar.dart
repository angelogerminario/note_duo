import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart' show FBuildContext, FButtonStyleDelta, FLucideIcons, FTappable;

import 'appear.dart';
import 'floating_bars.dart';
import 'floating_capsule.dart';
import 'menus.dart' show MenuOverBar;
import 'motion.dart';
import 'text_styles.dart';
import 'tokens.dart';
import 'top_band.dart';

/// The phone's one bar: a solid capsule floating over the page's bottom, in place of the tabs,
/// the page's header and the screens' circle. Its [leading] buttons (☰, ‹), the page's title in a
/// pill, its [trailing] ones (the tabs, ⋯). A tap on the pill opens the page's menu ([onTitle]), a
/// swipe across it goes to the tab beside ([onSwipe]).
///
/// [mini]: shrunk to the title alone, smaller, while the page scrolls down (a tap brings it back:
/// [onExpand]); its buttons fold into the pill. [hidden]: sunk below the screen's edge (the
/// keyboard and the note's toolbar take its place, the tabs overview covers it), never faded.
/// [top]: at the top instead, on a canvas, whose own toolbar rests at the bottom.
///
/// Its sizes are points, as iOS's own bars', whatever the Size option; it spans the screen's
/// width, over the folded Duo's strip too.
class PhoneBar extends StatefulWidget {
  const PhoneBar({
    super.key,
    required this.title,
    required this.leading,
    required this.trailing,
    required this.onTitle,
    this.titleMenu = true,
    this.onSwipe,
    this.mini = false,
    this.onExpand,
    this.hidden = false,
    this.top = false,
    this.titleKey,
  });

  final String title;

  /// The pill's key ('phone-title' by default).
  final Key? titleKey;
  final List<Widget> leading, trailing;

  /// A tap on the full bar's pill, given the pill: a menu opened from it goes over the bar,
  /// centred ([MenuOverBar]); its box is where an iPad's share sheet points.
  final ValueChanged<BuildContext> onTitle;

  /// Whether the pill opens a menu (a chevron after the title says so).
  final bool titleMenu;

  /// A swipe across the pill: 1 leftwards (the next tab), −1 rightwards.
  final ValueChanged<int>? onSwipe;

  final bool mini;
  final VoidCallback? onExpand;
  final bool hidden;
  final bool top;

  static const height = 56.0, miniHeight = 40.0, margin = 12.0;

  /// The title's size, full and shrunk, the buttons' and their icons'.
  static const titleSize = 16.0, miniTitleSize = 13.0, button = 44.0, iconSize = 22.0;

  /// The bar's buttons: forui's ghost icon button at [button] points, its icon free of forui's
  /// padding (at touch sizes it kept 18 of the 44).
  static final FButtonStyleDelta buttonStyle = .delta(
    iconContentStyle: .delta(
      constraints: BoxConstraints.tight(const Size.square(button)),
      padding: const .value(EdgeInsets.zero),
    ),
  );

  /// How far a finger goes across the pill to change the tab.
  static const swipe = 34.0;

  /// How far the bar's edge is from the screen's (its bottom, or its top: [top]).
  static double offset(BuildContext context, {required bool top, bool mini = false}) {
    final safe = MediaQuery.viewPaddingOf(context);
    // At the top, on the top band's line (the camera's beside it).
    if (top) return math.max(TopBand.topOf(context), TopBand.middleOf(context) - height / 2);
    return math.max(margin, safe.bottom - (mini ? 12 : 8));
  }

  /// The room the full bar takes at its edge, with a gap: the page's lists end clear of it.
  static double room(BuildContext context, {bool top = false}) =>
      offset(context, top: top) + height + context.tokens.gap;

  @override
  State<PhoneBar> createState() => _PhoneBarState();
}

class _PhoneBarState extends State<PhoneBar> {
  final _pill = GlobalKey(debugLabel: 'phone-title');

  /// The capsule's box: its buttons' menus go over it.
  final _capsule = GlobalKey(debugLabel: 'phone-bar');
  FloatingBars? _bars;
  double _drag = 0;
  bool _dragging = false;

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

  /// A bar of the page's own over the screen's bottom (the note's toolbar on a hardware
  /// keyboard: [FloatingBars]).
  bool get _covered {
    if (widget.top) return false;
    final screen = MediaQuery.sizeOf(context).height;
    final band = screen - PhoneBar.room(context);
    return _bars?.boxes.any((box) => box.bottom > band) ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = !widget.top && MediaQuery.viewInsetsOf(context).bottom > 0;
    final hidden = widget.hidden || keyboard || _covered;
    final mini = widget.mini && !widget.top;
    // Made way for typing (or the tabs): it comes back whole after.
    if (hidden && mini) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.mini) widget.onExpand?.call();
      });
    }
    return LayoutBuilder(
      builder: (context, constraints) => TweenAnimationBuilder<double>(
        tween: Tween(end: mini ? 1 : 0),
        duration: context.motion(Motion.sheet),
        curve: Motion.ease,
        builder: (context, t, _) => TweenAnimationBuilder<double>(
          tween: Tween(end: hidden ? 1 : 0),
          duration: context.motion(Motion.sheet),
          curve: Motion.ease,
          builder: (context, sunk, _) => _place(constraints.maxWidth, t, sunk),
        ),
      ),
    );
  }

  /// The capsule at [t] between full (0) and mini (1), [sunk] of the way out of sight.
  Widget _place(double screenWidth, double t, double sunk) {
    final tokens = context.tokens;
    final height = lerpDouble(PhoneBar.height, PhoneBar.miniHeight, t)!;
    // The screen's whole width, the folded Duo's strip on the right too; at the top in the
    // camera's row, short of it.
    final camera = widget.top ? TopBand.cameraRoomOf(context) : EdgeInsets.zero;
    final width = screenWidth - camera.horizontal;
    final miniWidth = (width * 0.5).clamp(160.0, 260.0);
    final side = lerpDouble(PhoneBar.margin, math.max(PhoneBar.margin, (width - miniWidth) / 2), t)!;
    final edge = lerpDouble(
      PhoneBar.offset(context, top: widget.top),
      PhoneBar.offset(context, top: widget.top, mini: true),
      t,
    )!;
    // Sunk all the way, it clears the screen's edge with its shadow.
    final at = edge - sunk * (edge + height + tokens.padding * 2);
    final capsule = IgnorePointer(
      ignoring: sunk > 0.5,
      child: Offstage(
        offstage: sunk >= 1,
        child: MenuOverBar(
          bar: _capsule,
          child: KeyedSubtree(
            key: _capsule,
            child: FloatingCapsule(key: const Key('phone-bar'), raised: true, child: _content(t)),
          ),
        ),
      ),
    );
    return Stack(
      children: [
        Positioned(
          key: const Key('phone-bar-slot'),
          left: camera.left + side,
          right: camera.right + side,
          top: widget.top ? at : null,
          bottom: widget.top ? null : at,
          height: height,
          child: capsule,
        ),
      ],
    );
  }

  Widget _content(double t) {
    final open = (1 - t).clamp(0.0, 1.0), shown = (1 - t * 2).clamp(0.0, 1.0);
    Widget fold(List<Widget> buttons, Alignment alignment) => ExcludeSemantics(
      excluding: t > 0.5,
      child: ClipRect(
        child: Align(
          alignment: alignment,
          widthFactor: open,
          child: Opacity(
            opacity: shown,
            child: Row(mainAxisSize: MainAxisSize.min, children: buttons),
          ),
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 6 * open),
      child: Row(
        children: [
          fold(widget.leading, Alignment.centerRight),
          Expanded(child: _title(t)),
          fold(widget.trailing, Alignment.centerLeft),
        ],
      ),
    );
  }

  Widget _title(double t) {
    final text = context.text;
    final style = text.md.semiBold.copyWith(
      fontSize: lerpDouble(PhoneBar.titleSize, PhoneBar.miniTitleSize, t),
    );
    final mini = widget.mini && !widget.top;
    final swipes = widget.onSwipe != null && !mini;
    final title = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 4,
      children: [
        Flexible(
          child: FadeNew(
            child: Text(
              widget.title,
              key: ValueKey(widget.title),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        ),
        if (widget.titleMenu && t < 0.5)
          Icon(FLucideIcons.chevronDown, size: 15, color: context.theme.colors.mutedForeground),
      ],
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: swipes ? (_) => _follow(dragging: true) : null,
      onHorizontalDragUpdate: swipes ? (d) => setState(() => _drag += d.delta.dx) : null,
      onHorizontalDragEnd: swipes ? _swiped : null,
      onHorizontalDragCancel: swipes ? () => _follow(dragging: false) : null,
      child: FTappable(
        key: _pill,
        semanticsLabel: mini ? 'Show the bar' : widget.title,
        onPress: () {
          if (mini) return widget.onExpand?.call();
          final pill = _pill.currentContext;
          if (pill != null) widget.onTitle(pill);
        },
        child: SizedBox.expand(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            // The title follows the finger a little, and goes back.
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: (_drag * 0.35).clamp(-40.0, 40.0)),
              duration: _dragging ? Duration.zero : context.motion(Motion.move),
              curve: Motion.ease,
              builder: (context, dx, child) => Transform.translate(offset: Offset(dx, 0), child: child),
              child: KeyedSubtree(key: widget.titleKey ?? const Key('phone-title'), child: title),
            ),
          ),
        ),
      ),
    );
  }

  /// A drag across the pill starts (from 0) or ends (the title goes back).
  void _follow({required bool dragging}) => setState(() {
    _dragging = dragging;
    _drag = 0;
  });

  void _swiped(DragEndDetails details) {
    final drag = _drag, velocity = details.primaryVelocity ?? 0;
    _follow(dragging: false);
    final far = drag.abs() > PhoneBar.swipe || (velocity.abs() > 400 && drag.abs() > 8);
    if (!far) return;
    context.theme.hapticFeedback.selectionClick().ignore();
    widget.onSwipe?.call(drag < 0 ? 1 : -1);
  }
}

/// The tabs' button: their count in a rounded square (Safari's).
class TabCountIcon extends StatelessWidget {
  const TabCountIcon({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final color = IconTheme.of(context).color ?? context.theme.colors.foreground;
    const size = 21.0;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.all(context.tokens.corner(6)),
          side: BorderSide(color: color, width: 2),
        ),
      ),
      child: Text(
        count > 99 ? '∞' : '$count',
        style: context.text.xs2.copyWith(color: color, fontSize: 11, fontWeight: FontWeight.w700, height: 1),
      ),
    );
  }
}

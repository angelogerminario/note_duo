import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart' show FBuildContext, FLucideIcons, FTappable;
import 'package:theme_files/theme_files.dart' show ShadowSize;

import 'floating_bars.dart';
import 'floating_capsule.dart';
import 'floating_nav_bar.dart';
import 'menus.dart' show MenuOverBar;
import 'motion.dart';
import 'phone_bar.dart';
import 'tokens.dart';

/// A phone's bar: the desktop's [bar] of the screens floating at the middle of the screen's bottom (the same
/// place on every screen), and left of it, where [onMenu] is given (every page but Home, which is the
/// sidebar's page), a solid circle with ☰ that opens the sidebar.
///
/// A page can have a round button of its own right beside the bar, where ☰ is, [start] and [end]
/// (Home's search and +: [PhoneNavButton]); a menu opened from one goes over it, on its side. They
/// sink with the bar.
///
/// [mini]: a note scrolled down: the bar rests as its circle ([FloatingNavBar.minimizable]: a tap opens
/// it), ☰ and the circle at the screen's left. [hidden]: sunk below the screen's edge (and the
/// keyboard, or a bar of the page's own over the bottom: the note's toolbar on a hardware keyboard,
/// [FloatingBars]), never faded.
///
/// Its sizes are points, whatever the Size option: items of 70 × 52.
class PhoneNav extends StatefulWidget {
  const PhoneNav({
    super.key,
    required this.bar,
    this.onMenu,
    this.start,
    this.end,
    this.mini = false,
    this.hidden = false,
  });

  final FloatingNavBar bar;
  final VoidCallback? onMenu;
  final Widget? start, end;
  final bool mini;
  final bool hidden;

  /// An item of the bar.
  static const item = Size(70, 52);

  /// The space between the bar and a button beside it (☰, [start], [end]).
  static const gap = 10.0;

  /// ☰'s key (the phone bar's was the same).
  static const menuKey = Key('toggle-sidebar');

  /// The bar's height (☰ is as wide).
  static double get height => FloatingNavBar.sizeOf(item, 1).height;

  /// How far the bar is from the screen's bottom (the phone bar's place).
  static double offset(BuildContext context) => PhoneBar.offset(context, top: false);

  /// The room the bar takes at the screen's bottom, with a gap: a page's lists end clear of it.
  static double room(BuildContext context) => offset(context) + height + context.tokens.gap;

  @override
  State<PhoneNav> createState() => _PhoneNavState();
}

class _PhoneNavState extends State<PhoneNav> {
  FloatingBars? _bars;

  /// The row from [PhoneNav.start] to [PhoneNav.end]: what their menus go over.
  final _row = GlobalKey(debugLabel: 'phone nav row');

  /// The last buttons beside the bar: seen while they shrink away.
  Widget? _start, _end;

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

  /// A bar of the page's own over the screen's bottom.
  bool get _covered {
    final band = MediaQuery.sizeOf(context).height - PhoneNav.room(context);
    return _bars?.boxes.any((box) => box.bottom > band) ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final media = MediaQuery.of(context);
    final hidden = widget.hidden || media.viewInsets.bottom > 0 || _covered;
    final menu = widget.onMenu != null;
    final height = PhoneNav.height;
    // The bar keeps the middle, with room for a button at each side of it (clear of the folded
    // Duo's strip): narrower on a narrow phone, the same on every screen.
    final beside = height + PhoneNav.gap;
    final between =
        media.size.width - 2 * (PhoneBar.margin + math.max(media.padding.left, media.padding.right) + beside);
    final bar = widget.bar.sized(
      widget.mini ? PhoneNav.item.width : widget.bar.sized(PhoneNav.item.width).itemWidthFor(between),
      minimizable: widget.mini,
    );
    final size = bar.size;
    _start = widget.start ?? _start;
    _end = widget.end ?? _end;
    // The bar in the middle of the screen (its whole width: the bars span the folded Duo's strip),
    // in the same place whether ☰ is beside it or not, ☰ left of it; while
    // the bar is a circle, both at the screen's left.
    final step = menu ? beside : 0.0;
    final barLeft = widget.mini
        ? PhoneBar.margin + media.padding.left + step
        : math.max((media.size.width - size.width) / 2, PhoneBar.margin + media.padding.left + step);
    final left = barLeft - step;
    final bottom = PhoneNav.offset(context);
    // Sunk all the way, it clears the screen's edge with its shadow.
    final depth = bottom + height + tokens.padding * 2;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: hidden ? 1 : 0),
      duration: context.motion(Motion.slide),
      curve: Motion.slideSpring,
      builder: (context, sunk, child) => Offstage(
        offstage: sunk >= 1,
        child: IgnorePointer(
          ignoring: sunk > 0.5,
          child: Transform.translate(offset: Offset(0, sunk * depth), child: child),
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            left: (media.size.width - size.width) / 2 - beside,
            width: size.width + 2 * beside,
            bottom: bottom,
            height: height,
            child: MenuOverBar(
              bar: _row,
              child: Row(
                key: _row,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _side(_start, height, shown: widget.start != null),
                  _side(_end, height, shown: widget.end != null),
                ],
              ),
            ),
          ),
          AnimatedPositioned(
            key: const Key('phone-nav-menu-slot'),
            duration: context.motion(Motion.slide),
            curve: Motion.slideSpring,
            // Gone, it shrinks away under the bar's end.
            left: menu ? left : barLeft,
            bottom: bottom,
            width: height,
            height: height,
            child: AnimatedScale(
              scale: menu ? 1 : 0,
              duration: context.motion(Motion.slide),
              curve: menu ? Motion.slideSpring : Curves.easeOutCubic,
              child: IgnorePointer(
                ignoring: !menu,
                child: ExcludeSemantics(
                  excluding: !menu,
                  child: PhoneNavButton(
                    key: PhoneNav.menuKey,
                    icon: FLucideIcons.panelLeft,
                    label: 'Sidebar',
                    onPress: widget.onMenu,
                  ),
                ),
              ),
            ),
          ),
          AnimatedPositioned(
            key: const Key('phone-nav-slot'),
            duration: context.motion(Motion.slide),
            curve: Motion.slideSpring,
            left: barLeft,
            bottom: bottom,
            width: size.width,
            height: height,
            child: bar,
          ),
        ],
      ),
    );
  }

  /// A button beside the bar, growing in and shrinking away in its place.
  Widget _side(Widget? child, double size, {required bool shown}) => SizedBox.square(
    dimension: size,
    child: child == null
        ? null
        : AnimatedScale(
            scale: shown ? 1 : 0,
            duration: context.motion(Motion.slide),
            curve: shown ? Motion.slideSpring : Curves.easeOutCubic,
            child: IgnorePointer(
              ignoring: !shown,
              child: ExcludeSemantics(excluding: !shown, child: child),
            ),
          ),
  );
}

/// A round button beside a phone's bar: a solid circle as the bar's own (☰, search), or, for
/// what the page is for, one in the accent ([primary]: Home's +). [turned]: its icon an eighth of a
/// turn round (the + of an open menu is a ×).
class PhoneNavButton extends StatelessWidget {
  const PhoneNavButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPress,
    this.primary = false,
    this.turned = false,
  });

  final IconData icon;

  /// Read out.
  final String label;
  final VoidCallback? onPress;
  final bool primary, turned;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final button = FTappable(
      style: FloatingNavBar.press,
      semanticsLabel: label,
      onPress: onPress,
      child: Center(
        child: AnimatedRotation(
          turns: turned ? 0.125 : 0,
          duration: context.motion(Motion.light),
          curve: Curves.easeOutCubic,
          child: Icon(
            icon,
            size: PhoneBar.iconSize,
            color: primary ? colors.primaryForeground : colors.foreground.withValues(alpha: 0.78),
          ),
        ),
      ),
    );
    if (!primary) return FloatingCapsule(child: button);
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: context.tokens.pill(),
        color: colors.primary,
        shadows: context.tokens.shadow(ShadowSize.md),
      ),
      child: button,
    );
  }
}

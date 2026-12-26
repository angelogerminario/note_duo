import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'motion.dart';
import 'tokens.dart';

// A menu taller than its room scrolls inside (menu_layout.dart). Small arrows at its top and bottom
// say there are more items that way, as a Mac's menus have; a tap on one scrolls a page that way.
// The keys keep the focused item clear of them.

/// A menu's list ([builder]'s, scrolled by the controller it is given) with its arrows.
class MenuScroll extends StatefulWidget {
  const MenuScroll({super.key, required this.builder});

  final Widget Function(ScrollController controller) builder;

  /// How tall an arrow's band is (its strip and its fade).
  static const band = 26.0;

  /// The menu list around [context], if it is in one.
  static MenuScrollState? maybeOf(BuildContext context) => context.findAncestorStateOfType<MenuScrollState>();

  @override
  State<MenuScroll> createState() => MenuScrollState();
}

class MenuScrollState extends State<MenuScroll> {
  final _controller = ScrollController();
  var _above = false, _below = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _metrics(ScrollMetrics m) {
    final above = m.extentBefore > 0.5, below = m.extentAfter > 0.5;
    if (above != _above || below != _below) {
      setState(() {
        _above = above;
        _below = below;
      });
    }
    return false;
  }

  /// A page up or down (a viewport less the arrows' bands).
  void _page({required bool down}) {
    if (!_controller.hasClients) return;
    final p = _controller.position;
    final step = math.max(p.viewportDimension - 2 * MenuScroll.band, p.viewportDimension / 2);
    _controller.jumpTo((p.pixels + (down ? step : -step)).clamp(p.minScrollExtent, p.maxScrollExtent));
  }

  /// Scrolls the item at [item] into view, clear of the arrows (the keys moved to it).
  void reveal(BuildContext item) {
    final box = item.findRenderObject();
    if (box == null || !_controller.hasClients) return;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return;
    final p = _controller.position;
    final atTop = viewport.getOffsetToReveal(box, 0).offset - MenuScroll.band;
    final atBottom = viewport.getOffsetToReveal(box, 1).offset + MenuScroll.band;
    final to = p.pixels > atTop ? atTop : (p.pixels < atBottom ? atBottom : p.pixels);
    final clamped = to.clamp(p.minScrollExtent, p.maxScrollExtent);
    if ((clamped - p.pixels).abs() < 0.5) return;
    _controller.jumpTo(clamped);
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollMetricsNotification>(
    onNotification: (n) => n.depth == 0 && _metrics(n.metrics),
    child: NotificationListener<ScrollUpdateNotification>(
      onNotification: (n) => n.depth == 0 && _metrics(n.metrics),
      child: Stack(
        children: [
          widget.builder(_controller),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _Arrow(
              key: const Key('menu-more-above'),
              up: true,
              shown: _above,
              onPress: () => _page(down: false),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: _Arrow(
              key: const Key('menu-more-below'),
              up: false,
              shown: _below,
              onPress: () => _page(down: true),
            ),
          ),
        ],
      ),
    ),
  );
}

/// An arrow over the list's edge: a strip of the menu's surface holding it (the item under it
/// hidden, never crossed by it), fading into the items. A tap scrolls that way.
class _Arrow extends StatelessWidget {
  const _Arrow({super.key, required this.up, required this.shown, required this.onPress});

  final bool up, shown;
  final VoidCallback onPress;

  /// The strip's height; the fade takes the rest of [MenuScroll.band].
  static const _strip = 16.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final fill = context.tokens.ui.popover.withValues(alpha: 0.96);
    final strip = SizedBox(
      height: _strip,
      child: ColoredBox(
        color: fill,
        child: Center(
          child: Icon(
            up ? FLucideIcons.chevronUp : FLucideIcons.chevronDown,
            size: 14,
            color: colors.mutedForeground,
          ),
        ),
      ),
    );
    final fade = SizedBox(
      height: MenuScroll.band - _strip,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: up ? Alignment.topCenter : Alignment.bottomCenter,
            end: up ? Alignment.bottomCenter : Alignment.topCenter,
            colors: [fill, fill.withValues(alpha: 0)],
          ),
        ),
      ),
    );
    return IgnorePointer(
      ignoring: !shown,
      child: AnimatedOpacity(
        opacity: shown ? 1 : 0,
        duration: context.motion(Motion.light),
        child: ExcludeSemantics(
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onPress,
              child: Column(mainAxisSize: MainAxisSize.min, children: up ? [strip, fade] : [fade, strip]),
            ),
          ),
        ),
      ),
    );
  }
}

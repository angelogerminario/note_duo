import 'package:flutter/widgets.dart';

import '../design/design.dart';
import 'destination_icon.dart';
import 'tab_drag.dart';

/// The tab floating under the finger ([TabDragController.dragging]), in the overlay so it
/// passes over the sidebar too: the tab as a card, lifted (a little bigger, a soft shadow), a little
/// smaller over a place it would land. Released over one it fades where it is as the page takes it;
/// anywhere else it flies back into its strip.
class FloatingTabLayer extends StatefulWidget {
  const FloatingTabLayer({super.key, required this.controller});

  final TabDragController controller;

  @override
  State<FloatingTabLayer> createState() => _FloatingTabLayerState();
}

class _FloatingTabLayerState extends State<FloatingTabLayer> with SingleTickerProviderStateMixin {
  static const _back = Motion.move, _fade = Motion.light;

  late final _settle = AnimationController(vsync: this)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.controller.settled();
    });

  /// Where the pointer let go.
  Offset? _releasedAt;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _settle.dispose();
    super.dispose();
  }

  void _changed() {
    final controller = widget.controller;
    if (controller.landed case final landed? when _releasedAt == null) {
      _releasedAt = controller.position;
      final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      _settle.duration = still ? Duration.zero : (landed ? _fade : _back);
      _settle.forward(from: 0);
    } else if (controller.landed == null) {
      _releasedAt = null;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final drag = controller.dragging;
    if (drag == null) return const SizedBox.shrink();
    final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
    final origin = overlay is RenderBox && overlay.hasSize ? overlay.localToGlobal(Offset.zero) : Offset.zero;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _settle,
        builder: (context, _) {
          final landed = controller.landed;
          final released = _releasedAt;
          final t = _settle.value;
          var at = controller.position - drag.grab;
          var opacity = 1.0;
          var scale = controller.target == null ? 1.05 : 0.94;
          if (landed != null && released != null) {
            if (landed) {
              at = released - drag.grab;
              opacity = 1 - t;
              scale = 0.94 - 0.1 * t;
            } else {
              final back = Motion.ease.transform(t);
              at = Offset.lerp(released - drag.grab, drag.origin.topLeft, back)!;
              scale = 1.05 - 0.05 * back;
            }
          }
          at -= origin;
          return Stack(
            children: [
              Positioned(
                left: at.dx,
                top: at.dy,
                child: Opacity(
                  opacity: opacity.clamp(0, 1),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: scale),
                    duration: Motion.light,
                    curve: Motion.ease,
                    builder: (context, s, child) => Transform.scale(scale: s, child: child),
                    child: _FloatingTab(drag: drag),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FloatingTab extends StatelessWidget {
  const _FloatingTab({required this.drag});

  final TabDragging drag;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors, tokens = context.tokens, text = context.text;
    final destination = drag.tab.destination;
    return Container(
      key: const Key('floating-tab'),
      width: drag.origin.width,
      height: drag.origin.height - 4,
      padding: EdgeInsets.symmetric(horizontal: 12 * tokens.scaling),
      decoration: ShapeDecoration(
        color: tokens.activeTab,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.all(tokens.corner(10)),
          side: BorderSide(color: tokens.pageEdge),
        ),
        shadows: [
          BoxShadow(
            color: colors.foreground.withValues(alpha: 0.18),
            blurRadius: 18 * tokens.scaling,
            offset: Offset(0, 8 * tokens.scaling),
          ),
        ],
      ),
      child: Row(
        spacing: 6,
        children: [
          Icon(destinationIcon(context, destination), size: 16, color: colors.primary),
          Expanded(
            child: Text(
              destination.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.sm.medium,
            ),
          ),
        ],
      ),
    );
  }
}

/// Where the floating tab would land, over the page ([TabDragController.target]): the half a
/// new side takes or the side it moves to, a faint accent sheet with its edge and a label
/// saying what a release does; a caret between two tabs of a strip. It glides from one place
/// to the next and fades away when there is none. [rectOf] gives a place's sheet (or caret) in
/// the page.
class DropPreview extends StatelessWidget {
  const DropPreview({super.key, required this.controller, required this.rectOf});

  final TabDragController controller;
  final Rect Function(TabDrop drop) rectOf;

  static const _glide = Motion.light;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _Sheet(
        drop: controller.landed == null && controller.dragging != null ? controller.target : null,
        rectOf: rectOf,
      ),
    ),
  );
}

/// The preview keeps its last place while it fades out.
class _Sheet extends StatefulWidget {
  const _Sheet({required this.drop, required this.rectOf});

  final TabDrop? drop;
  final Rect Function(TabDrop drop) rectOf;

  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> {
  TabDrop? _last;

  @override
  Widget build(BuildContext context) {
    final drop = widget.drop;
    final shown = drop ?? _last;
    // A sheet that appears starts where it is (no glide in from the last one's place).
    final glide = drop != null && _last != null && _last.runtimeType == drop.runtimeType;
    _last = shown;
    if (shown == null) return const SizedBox.shrink();
    final tokens = context.tokens;
    final rect = widget.rectOf(shown);
    final caret = shown is StripDrop;
    return Stack(
      children: [
        AnimatedPositioned.fromRect(
          key: const Key('drop-preview'),
          rect: rect,
          duration: glide ? DropPreview._glide : Duration.zero,
          curve: Motion.ease,
          child: AnimatedOpacity(
            opacity: drop == null ? 0 : 1,
            duration: Motion.light,
            child: caret
                ? DecoratedBox(
                    decoration: ShapeDecoration(color: context.theme.colors.primary, shape: tokens.pill()),
                  )
                : DecoratedBox(
                    decoration: ShapeDecoration(
                      color: tokens.dropZone,
                      shape: RoundedSuperellipseBorder(
                        borderRadius: BorderRadius.all(tokens.corner(14)),
                        side: BorderSide(color: tokens.dropZoneEdge, width: 1.5),
                      ),
                    ),
                    // Above the middle, clear of the finger and the tab it holds.
                    child: Align(
                      alignment: const Alignment(0, -0.6),
                      child: _Label(drop: shown),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// What a release does, on a pill in the sheet's middle.
class _Label extends StatelessWidget {
  const _Label({required this.drop});

  final TabDrop drop;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors, tokens = context.tokens, text = context.text;
    final (icon, label) = switch (drop) {
      SplitDrop(right: true) => (FLucideIcons.panelRight, 'Open on the Right'),
      SplitDrop(right: false) => (FLucideIcons.panelLeft, 'Open on the Left'),
      PaneDrop() => (FLucideIcons.arrowRightLeft, 'Move to This Side'),
      StripDrop() => (FLucideIcons.arrowRightLeft, ''),
    };
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12 * tokens.scaling, vertical: 6 * tokens.scaling),
      decoration: ShapeDecoration(
        color: colors.background,
        shape: tokens.pill(side: BorderSide(color: tokens.dropZoneEdge)),
        shadows: [
          BoxShadow(color: colors.foreground.withValues(alpha: 0.08), blurRadius: 8 * tokens.scaling),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Icon(icon, size: 14, color: colors.primary),
          Text(label, key: const Key('drop-label'), style: text.sm.medium),
        ],
      ),
    );
  }
}

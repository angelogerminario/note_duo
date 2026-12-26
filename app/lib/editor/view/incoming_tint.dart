import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';

/// A block tinted while text that just came from elsewhere (sync, another app) fades out of
/// it (internal EDITOR §7): [tint] runs from 1 (shown) to 0. Always in the tree, so the block keeps
/// its state when the tint comes and goes.
class IncomingTint extends StatelessWidget {
  const IncomingTint({super.key, required this.tint, required this.child});

  final Animation<double> tint;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: tint,
    child: child,
    builder: (context, child) {
      final theme = context.theme;
      final v = tint.value;
      return DecoratedBox(
        decoration: BoxDecoration(
          color: v == 0 ? null : theme.colors.primary.withValues(alpha: 0.16 * v),
          borderRadius: theme.style.borderRadius.sm,
        ),
        child: child,
      );
    },
  );
}

/// The tint of incoming text: held, then faded, over two seconds; at rest (completed) it is 0.
AnimationController incomingTintController(TickerProvider vsync) =>
    AnimationController(vsync: vsync, duration: const Duration(seconds: 2), value: 1);

Animation<double> incomingTintOf(AnimationController controller) => Tween<double>(begin: 1, end: 0).animate(
  CurvedAnimation(
    parent: controller,
    curve: const Interval(0.6, 1, curve: Curves.easeOut),
  ),
);

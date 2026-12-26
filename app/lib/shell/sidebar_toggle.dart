import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import 'shell_state.dart';
import 'slide_edges.dart';

/// The sidebar's button, once on screen: in the sidebar's own top row while it is open
/// ([SidebarOwnToggle]), else first in the page's bar or, on Home, before the tabs. As the sidebar slides
/// one fades and shrinks away before the other comes, with the slide.
class SidebarToggle extends StatelessWidget {
  const SidebarToggle({super.key});

  /// How wide it is: what a row of the page gives back once the sidebar is beside it
  /// ([AtEdge.button]).
  static double widthOf(BuildContext context) => context.theme.style.sizes.field.sm;

  @override
  Widget build(BuildContext context) {
    final column = SlideEdges.maybeOf(context)?.left;
    if (column == null) return const _Button();
    return ListenableBuilder(
      listenable: column,
      child: const _Button(),
      builder: (context, button) => _Coming(at: 1 - column.openness, child: button!),
    );
  }
}

class _Button extends ConsumerWidget {
  const _Button();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ChromeButton(
    key: const Key('toggle-sidebar'),
    icon: AppIcons.sidebar,
    semanticsLabel: 'Sidebar',
    onPress: () => ref.read(shellProvider.notifier).toggleSidebar(),
  );
}

/// [child] [at] of the way in (0 to 1): nothing of it over the first part, while the other button goes.
class _Coming extends StatelessWidget {
  const _Coming({required this.at, required this.child});

  final double at;
  final Widget child;

  static const _curve = Interval(0.45, 1), _from = 0.7;

  @override
  Widget build(BuildContext context) {
    final t = _curve.transform(at.clamp(0.0, 1.0));
    return IgnorePointer(
      ignoring: t < 0.5,
      child: Opacity(
        opacity: t,
        child: Transform.scale(scale: _from + (1 - _from) * t, child: child),
      ),
    );
  }
}

/// The button in the sidebar's own top row; nothing once the sidebar has slid away, or where it is
/// no column (a phone's drawer).
class SidebarOwnToggle extends StatelessWidget {
  const SidebarOwnToggle({super.key});

  @override
  Widget build(BuildContext context) {
    final column = SlideEdges.maybeOf(context)?.left;
    if (column == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: column,
      child: const _Button(),
      builder: (context, button) =>
          column.value > 0 ? _Coming(at: column.openness, child: button!) : const SizedBox.shrink(),
    );
  }
}

/// The sidebar under a window whose buttons stand over it (the Mac's): [SidebarOwnToggle] at the end
/// of their row. Elsewhere it is in the vault's row (`ShellSidebar`).
class SidebarCaptionRow extends StatelessWidget {
  const SidebarCaptionRow({super.key, required this.child});

  final Widget child;

  /// Whether the window's buttons have a row of the sidebar.
  static bool shows(BuildContext context) =>
      WindowCaption.maybeOf(context)?.side == CaptionSide.leading && SlideEdges.maybeOf(context) != null;

  @override
  Widget build(BuildContext context) {
    if (!shows(context)) return child;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        PositionedDirectional(
          top: 0,
          end: context.tokens.gap,
          height: WindowCaption.maybeOf(context)!.height,
          child: const Center(child: SidebarOwnToggle()),
        ),
      ],
    );
  }
}

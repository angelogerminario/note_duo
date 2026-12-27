import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'text_styles.dart';
import 'tokens.dart';
import 'touch.dart';

/// What letting go here would do ("Add 3 files to Travel"), beside a drag from another app; with
/// [refused], why it can't go here.
class DropLabel extends StatelessWidget {
  const DropLabel(this.label, {super.key, this.refused = false});

  final String label;
  final bool refused;

  /// [child] beside the pointer at [at], above a finger that would hide it, always inside the window.
  static Widget beside(Offset at, {required Widget child}) => _Beside(at: at, child: child);

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens, colors = context.theme.colors, gap = tokens.gap;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.ui.popover,
        borderRadius: BorderRadius.all(tokens.corner(8)),
        border: Border.all(color: colors.border),
        boxShadow: tokens.windowShadow,
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: gap * 1.25, vertical: gap * 0.75),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: gap * 0.75,
          children: [
            Icon(
              refused ? FLucideIcons.ban : FLucideIcons.plus,
              size: 16 * tokens.scaling,
              color: refused ? colors.mutedForeground : colors.primary,
            ),
            Flexible(
              child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.sm),
            ),
          ],
        ),
      ),
    );
  }
}

class _Beside extends StatelessWidget {
  const _Beside({required this.at, required this.child});

  final Offset at;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomSingleChildLayout(
    delegate: _BesideLayout(at, above: context.isTouch, gap: context.tokens.gap),
    child: child,
  );
}

class _BesideLayout extends SingleChildLayoutDelegate {
  const _BesideLayout(this.at, {required this.above, required this.gap});

  final Offset at;
  final bool above;
  final double gap;

  static const _widest = 320.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(maxWidth: (constraints.maxWidth - gap * 2).clamp(0, _widest));

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final right = size.width - childSize.width - gap, bottom = size.height - childSize.height - gap;
    final wanted = above
        ? Offset(at.dx - childSize.width / 2, at.dy - childSize.height - gap * 8)
        : at + Offset(gap * 2, gap * 2.5);
    // At the window's end it goes to the pointer's other side.
    final dx = !above && wanted.dx > right ? at.dx - childSize.width - gap * 2 : wanted.dx;
    final dy = !above && wanted.dy > bottom ? at.dy - childSize.height - gap * 2 : wanted.dy;
    return Offset(dx.clamp(gap, right < gap ? gap : right), dy.clamp(gap, bottom < gap ? gap : bottom));
  }

  @override
  bool shouldRelayout(_BesideLayout old) => old.at != at || old.above != above || old.gap != gap;
}

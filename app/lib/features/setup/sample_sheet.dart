import 'package:flutter/widgets.dart';

import '../../design/design.dart';

/// What the setup's pictures lie on: a sheet with a line and a soft shadow round it. [openBelow]: it goes
/// on under the picture's lower edge, so only its upper corners are round.
class SampleSheet extends StatelessWidget {
  const SampleSheet({super.key, this.openBelow = false, required this.child});

  final bool openBelow;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens, colors = context.theme.colors;
    final corner = tokens.corner(12),
        corners = BorderRadius.vertical(top: corner, bottom: openBelow ? Radius.zero : corner);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: corners,
        boxShadow: tokens.shadow(ShadowSize.lg),
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: corners,
          border: Border.all(color: colors.border),
        ),
        child: ClipRRect(borderRadius: corners, child: child),
      ),
    );
  }
}

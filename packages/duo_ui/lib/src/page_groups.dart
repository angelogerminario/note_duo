import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'tokens.dart';

/// A page of rounded groups on a quiet ground (a phone's Home): the ground's colour, the groups'
/// and their box: the theme's frame with its cards on it, or, where the two are one colour, its sunk
/// ground's groups.
abstract final class PageGroups {
  static Color ground(BuildContext context) => context.tokens.sidebarBackground;

  static Color fill(BuildContext context) {
    final colors = context.theme.colors;
    return colors.card == ground(context) ? colors.muted : colors.card;
  }

  static BorderRadius radius(BuildContext context) => context.theme.style.borderRadius.xl;

  static BoxDecoration box(BuildContext context) =>
      BoxDecoration(color: fill(context), borderRadius: radius(context));
}

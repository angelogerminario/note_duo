import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'tokens.dart';

/// forui's popover menu's item groups, see-through: the menu's solid pill shows under its
/// items (the pen panel's surface), under one that is off too; an item hovered, pressed or focused
/// keeps forui's fill.
FItemGroupStyle menuGroupStyle(BuildContext context) {
  const clear = Color(0x00000000);
  final colors = context.theme.colors;
  return context.theme.popoverMenuStyle.itemGroupStyle.copyWith(
    decoration: .value(const ShapeDecoration(shape: RoundedRectangleBorder())),
    itemStyles: .delta([
      .all(
        .delta(
          backgroundColor: const FVariants.all(clear),
          contentDecoration: .delta([
            .base(const .shapeDelta(color: clear)),
            .exact({.disabled}, const .shapeDelta(color: clear)),
          ]),
          // Off, the icon is as pale as the words, not a pale accent.
          contentStyle: .delta(
            prefixIconStyle: .delta([
              .exact({.disabled}, .delta(color: colors.disable(colors.mutedForeground))),
            ]),
          ),
        ),
      ),
    ]),
  );
}

/// forui's item groups on the popover's colour (the command palette, shadcn/ui's `Command`):
/// their frame and rows filled with it, rows lit in the accent.
FItemGroupStyle popoverGroupStyle(BuildContext context) {
  final theme = context.theme;
  final tokens = context.tokens;
  final ui = tokens.ui;
  return FItemGroupStyle.inherit(
    colors: ui.popoverColors(theme.colors).copyWith(background: ui.popover),
    typography: theme.typography,
    style: theme.style,
    hapticFeedback: theme.hapticFeedback,
    touch: tokens.scaling > 1,
  );
}

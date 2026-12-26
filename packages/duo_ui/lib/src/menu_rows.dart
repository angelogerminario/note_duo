import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'menu_entry.dart' show MenuScope;
import 'text_styles.dart';
import 'tokens.dart';

// A menu's rows with more than one thing in them (menus.dart's, in a menu or in a sheet
// (menu_sheet.dart)): the big buttons of what is done most, and a few choices side by side.

/// What a menu is for most of the time, as a row of big buttons: [MenuButton]s of one width.
class MenuButtons extends StatelessWidget with FItemMixin {
  const MenuButtons({super.key, required this.buttons});

  final List<MenuButton> buttons;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap / 2;
    return Padding(
      padding: EdgeInsets.all(gap),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: gap,
        children: [for (final button in buttons) Expanded(child: button)],
      ),
    );
  }
}

/// One of [MenuButtons]: its [icon] over its [title]. It closes the menu, then runs [onPress]; or
/// shows [submenu] in the menu, as a `MenuSubmenu` does.
class MenuButton extends StatelessWidget {
  const MenuButton({super.key, required this.icon, required this.title, this.onPress, this.submenu});

  final IconData icon;
  final String title;
  final VoidCallback? onPress;
  final List<FItemGroupMixin>? submenu;

  /// Its least height and width: a finger's.
  static const least = Size(56, 52);

  VoidCallback? _press(BuildContext context) {
    if (submenu case final submenu?) {
      final open = MenuScope.of(context)?.onSubmenu;
      return open == null ? null : () => open(title, submenu);
    }
    if (onPress case final press?) {
      return () {
        MenuScope.close(context);
        press();
      };
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens, colors = context.theme.colors;
    final press = _press(context);
    final ink = press == null ? colors.disable(colors.foreground) : colors.foreground;
    return FTappable(
      semanticsLabel: title,
      onPress: press,
      builder: (context, variants, _) => DecoratedBox(
        decoration: BoxDecoration(
          color: variants.contains(FTappableVariant.pressed) || variants.contains(FTappableVariant.hovered)
              ? colors.hover(colors.secondary)
              : colors.secondary,
          borderRadius: context.theme.style.borderRadius.md,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: least.width, minHeight: least.height * tokens.scaling),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 4, vertical: tokens.gap * 0.75),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: tokens.gap / 2,
              children: [
                Icon(icon, size: 18 * tokens.scaling, color: ink),
                // A long word (or large text) shrinks to its button.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(title, maxLines: 1, style: context.text.xs.copyWith(color: ink)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A choice of few in one row of a menu, side by side, the one that holds filled: how a note
/// shows. A tap closes the menu and picks it.
class MenuChoices extends StatelessWidget with FItemMixin {
  const MenuChoices({super.key, required this.choices});

  final List<MenuChoice> choices;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens, colors = context.theme.colors;
    return Padding(
      padding: EdgeInsets.all(tokens.gap / 2),
      child: DecoratedBox(
        decoration: BoxDecoration(color: colors.muted, borderRadius: context.theme.style.borderRadius.md),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: Row(
            children: [
              for (final choice in choices)
                Expanded(
                  child: FTappable(
                    key: choice.key,
                    semanticsLabel: choice.name ?? choice.title,
                    semanticsInMutuallyExclusiveGroup: true,
                    selected: choice.checked,
                    onPress: () {
                      MenuScope.close(context);
                      choice.onPress();
                    },
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: choice.checked ? colors.background : const Color(0x00000000),
                        borderRadius: context.theme.style.borderRadius.sm,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minWidth: 52,
                          minHeight: math.max(44, 34 * tokens.scaling),
                        ),
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                choice.title,
                                maxLines: 1,
                                style: choice.checked ? context.text.sm.semiBold : context.text.mutedSm,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One of [MenuChoices]: its short [title], its whole [name] for a screen reader.
class MenuChoice {
  const MenuChoice({this.key, required this.title, this.name, required this.checked, required this.onPress});

  final Key? key;
  final String title;
  final String? name;
  final bool checked;
  final VoidCallback onPress;
}

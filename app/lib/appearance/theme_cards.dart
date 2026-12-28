import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../services/services.dart';
import 'add_theme.dart';
import 'theme_actions.dart';
import 'theme_pick.dart';
import 'theme_shelf.dart';

/// Whether themes can be kept: a vault is open that can be written.
bool _writable(WidgetRef ref) => ref.watch(openVaultProvider.select((s) => s.value?.readOnly)) == false;

/// The themes as cards, the vault's after the app's: eight beside each other where they fit, else four.
/// More are further rows; as a [shelf] (on a phone) there are two rows at most, and it scrolls sideways.
/// [plain]: a tap picks and that is all, with no notice to take it back and no menu.
class ThemeGrid extends ConsumerWidget {
  const ThemeGrid({super.key, this.shelf = false, this.plain = false});

  final bool shelf, plain;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inUse = ref.watch(appearanceProvider.select((o) => o.theme));
    final choices = ref.watch(themeChoicesProvider);
    final current = themeInUse(choices, inUse).id;
    final writable = _writable(ref);
    final cards = [
      for (final c in choices)
        ThemeCard(
          key: ValueKey(c.id),
          id: c.id,
          name: c.name,
          doc: c.look,
          inUse: c.id == current,
          onPress: plain
              ? () => ref.read(appearanceProvider.notifier).change((o) => o.themed(c.id))
              : () => pickTheme(context, ref, c.id, name: c.name),
          menu: plain ? const [] : themeMenu(context, ref, c, writable: writable),
        ),
    ];
    final gap = context.tokens.gap * 1.25;
    // Wide enough for a theme's name.
    final least = 68 * MediaQuery.textScalerOf(context).scale(16).clamp(16, 26) / 16;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth, fit = reflowColumns(width, least, gap);
        final beside = fit >= 8 ? 8 : fit.clamp(1, 4);
        if (shelf) {
          return ThemeShelf(
            beside: beside,
            width: width,
            gap: gap,
            shown: choices.indexWhere((c) => c.id == current),
            children: cards,
          );
        }
        return ReflowGrid(
          mode: ReflowMode.grid,
          // A hair less, so rounding never costs a column.
          minColumnWidth: (width - gap * (beside - 1)) / beside - 0.1,
          gap: gap,
          children: cards,
        );
      },
    );
  }
}

/// ＋ and ⋯ at the end of the themes' heading: a theme added, and what can be done with the one in use.
class ThemeButtons extends ConsumerWidget {
  const ThemeButtons({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = themeInUse(
      ref.watch(themeChoicesProvider),
      ref.watch(appearanceProvider.select((o) => o.theme)),
    );
    final writable = _writable(ref);
    final diameter = context.isTouch ? 36.0 : 28.0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (writable)
          RoundButton(
            key: const Key('theme-add'),
            icon: AppIcons.add,
            variant: .ghost,
            diameter: diameter,
            semanticsLabel: 'Add a Theme',
            onPress: () => unawaited(addTheme(context, ref)),
          ),
        Builder(
          builder: (anchor) => RoundButton(
            key: const Key('theme-more'),
            icon: AppIcons.more,
            variant: .ghost,
            diameter: diameter,
            semanticsLabel: 'More for ${theme.name}',
            onPress: () => showMenuOverlay(
              context: anchor,
              key: const Key('theme-menu'),
              menu: themeMenu(context, ref, theme, writable: writable),
            ).ignore(),
          ),
        ),
      ],
    );
  }
}

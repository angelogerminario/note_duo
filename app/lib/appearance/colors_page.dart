import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:theme_files/theme_files.dart';

import '../design/design.dart';
import 'adjust_section.dart';
import 'theme_colors.dart';
import 'theme_pick.dart';

/// Every colour of the look, in the mode on screen; a changed one says so, and one that is hard to
/// read can be mended. A tap opens one ([open], its key).
class ColorsPage extends ConsumerWidget {
  const ColorsPage({super.key, required this.open});

  final ValueChanged<String> open;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = themeBrightness(context.theme.colors.brightness);
    final options = ref.watch(appearanceProvider);
    final colors = ref.watch(themeDocProvider).colors(mode);
    final changed = changedColors(options, mode);
    final other = otherChanges(options, mode);
    Widget rows(Iterable<String> keys, {String? title}) => SettingsSection(
      title: title,
      children: [
        for (final key in keys)
          _ColorRow(
            name: key,
            open: open,
            color: Color(colors[key]!),
            changed: changed.contains(key),
            fix: options.custom.colors(mode).containsKey(key) ? readable(key, colors) : null,
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.padding,
      children: [
        // Light and dark have colours of their own.
        const ModeBar(),
        rows(listedColors.keys),
        if (other.isNotEmpty) rows(other, title: 'Your Changes'),
        rows(ColorSlots.callouts, title: 'Callouts'),
        rows(ColorSlots.code, title: 'Code'),
        const UndoAllButton(),
      ],
    );
  }
}

/// A colour: its swatch and name, "Changed" under it, or Fix beside it.
class _ColorRow extends StatelessWidget with FTileMixin {
  const _ColorRow({
    required this.name,
    required this.open,
    required this.color,
    required this.changed,
    required this.fix,
  });

  /// Its key in the theme.
  final String name;
  final ValueChanged<String> open;
  final Color color;
  final bool changed;

  /// The colour that can be read, where this one can't.
  final int? fix;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return FTile(
      key: Key('theme-color-$name'),
      prefix: ColorSwatchBox(color),
      title: Text(colorName(name)),
      subtitle: fix != null
          ? Text('Hard to read', style: TextStyle(color: colors.error))
          : changed
          ? const Text('Changed')
          : null,
      suffix: switch (fix) {
        final fixed? => FixColorButton(name: name, fixed: fixed),
        null => const Icon(FLucideIcons.chevronRight),
      },
      onPress: () => open(name),
    );
  }
}

/// Moves a colour as far as it takes to be read.
class FixColorButton extends ConsumerWidget {
  const FixColorButton({super.key, required this.name, required this.fixed});

  final String name;
  final int fixed;

  @override
  Widget build(BuildContext context, WidgetRef ref) => FButton(
    key: Key('theme-fix-$name'),
    variant: .outline,
    size: .sm,
    mainAxisSize: .min,
    onPress: () => ref
        .read(appearanceProvider.notifier)
        .change((o) => withColor(o, themeBrightness(context.theme.colors.brightness), name, fixed)),
    child: const Text('Fix'),
  );
}

class ColorSwatchBox extends StatelessWidget {
  const ColorSwatchBox(this.color, {super.key, this.side = 20});

  final Color color;
  final double side;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: side * context.tokens.scaling,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.all(context.tokens.corner(5)),
        border: Border.all(color: context.theme.colors.border),
      ),
    ),
  );
}

/// Takes back every change made on the theme in use, at once, with Undo; nothing while there are none.
class UndoAllButton extends ConsumerWidget {
  const UndoAllButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(appearanceProvider.select((o) => o.changed))) return const SizedBox.shrink();
    return FButton(
      key: const Key('theme-undo-all'),
      variant: .outline,
      onPress: () => _undoAll(context, ref),
      child: const Text('Undo All Changes'),
    );
  }
}

/// [UndoAllButton] as a row of a group: for a page that shows it only while there are changes.
class UndoAllRow extends ConsumerWidget with FTileMixin {
  const UndoAllRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => FTile(
    key: const Key('theme-undo-all'),
    prefix: const Icon(FLucideIcons.undo2),
    title: const Text('Undo All Changes'),
    onPress: () => _undoAll(context, ref),
  );
}

void _undoAll(BuildContext context, WidgetRef ref) =>
    changeLook(context, ref, 'Changes undone', (o) => o.unchanged());

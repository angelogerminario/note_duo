import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:theme_files/theme_files.dart';

import '../design/design.dart';
import '../services/services.dart';
import 'steps_row.dart';
import 'theme_colors.dart';
import 'theme_values.dart';

String _modeLabel(AppearanceMode mode) => mode.label;

void _setMode(WidgetRef ref, AppearanceMode mode) =>
    ref.read(appearanceProvider.notifier).change((o) => o.copyWith(mode: mode));

/// System, light or dark, across the page.
class ModeBar extends ConsumerWidget {
  const ModeBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SegmentBar<AppearanceMode>(
    id: 'theme-mode',
    title: 'Mode',
    value: ref.watch(appearanceProvider.select((o) => o.mode)),
    values: AppearanceMode.values,
    label: _modeLabel,
    onChanged: (m) => _setMode(ref, m),
  );
}

/// [ModeBar] as a row with its name, for a window.
class ModeRow extends ConsumerWidget with FTileMixin {
  const ModeRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SegmentChoice<AppearanceMode>(
    id: 'theme-mode',
    icon: FLucideIcons.sunMoon,
    title: 'Mode',
    value: ref.watch(appearanceProvider.select((o) => o.mode)),
    values: AppearanceMode.values,
    label: _modeLabel,
    onChanged: (m) => _setMode(ref, m),
  );
}

/// What can be changed on the theme in use, a row each: the accent, the contrast, the corners, then
/// the rows that open a page of their own: [onText]'s, [onColors]'s, and [onAccent]'s for one by hand.
class AdjustSection extends ConsumerWidget {
  const AdjustSection({
    super.key,
    this.compact = false,
    required this.onText,
    required this.onColors,
    required this.onAccent,
  });

  /// On a phone: every row but the accent's on one line.
  final bool compact;
  final VoidCallback onText, onColors, onAccent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final options = ref.watch(appearanceProvider);
    final doc = ref.watch(themeDocProvider);
    final mode = themeBrightness(context.theme.colors.brightness);
    final changed = changedColors(options, mode).length;
    return SettingsSection(
      children: [
        AccentRow(onOwn: onAccent),
        SettingsLink(
          key: const Key('theme-colors'),
          icon: FLucideIcons.swatchBook,
          title: 'Colors',
          value: changed == 0 ? null : '$changed changed',
          onPressed: onColors,
        ),
        SettingsLink(
          key: const Key('theme-text'),
          icon: FLucideIcons.type,
          title: 'Text',
          value: noteFontName(doc, mode),
          onPressed: onText,
        ),
        ContrastRow(compact: compact),
        const CornersRow(),
      ],
    );
  }
}

/// The contrast: soft, normal, high.
class ContrastRow extends ConsumerWidget with FTileMixin {
  const ContrastRow({super.key, required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) => StepsRow<ThemeContrast>(
    compact: compact,
    id: 'theme-contrast',
    icon: FLucideIcons.contrast,
    title: 'Contrast',
    value: ref.watch(appearanceProvider.select((o) => o.contrast)),
    values: const [ThemeContrast.soft, ThemeContrast.normal, ThemeContrast.high],
    label: (c) => switch (c) {
      ThemeContrast.soft => 'Soft',
      ThemeContrast.normal => 'Normal',
      ThemeContrast.high => 'High',
    },
    onChanged: (c) => ref.read(appearanceProvider.notifier).change((o) => o.copyWith(contrast: c)),
  );
}

/// How round the corners are, the theme's own among the steps.
class CornersRow extends ConsumerWidget with FTileMixin {
  const CornersRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(appearanceProvider.select((o) => o.theme));
    final vault = ref.watch(vaultThemesProvider).value ?? const VaultThemes();
    final own = pickedTheme(theme, vault).radius ?? 1;
    final radius = ref.watch(themeDocProvider).radius ?? 1;
    return SettingsChoice<double>(
      id: 'theme-roundness',
      icon: FLucideIcons.squareRoundCorner,
      title: 'Corners',
      value: radius,
      values: stepValues(roundnessSteps, own)
        ..addAll([if (radius != own && !roundnessSteps.any((s) => s.$1 == radius)) radius]),
      label: (v) => v == own ? 'Theme’s Own' : stepLabel(roundnessSteps, v),
      onChanged: (v) => ref
          .read(appearanceProvider.notifier)
          .change((o) => o.copyWith(custom: o.custom.withRadius(v == own ? null : v))),
    );
  }
}

/// The font a note is written in, by [doc] in [mode].
String noteFontName(ThemeDoc doc, ThemeBrightness mode) => doc.fontsIn(mode).note ?? DefaultFonts.sans;

/// The accent as dots: the theme's own, the hues, and one picked by hand ([onOwn]).
class AccentRow extends ConsumerWidget with FTileMixin {
  const AccentRow({super.key, required this.onOwn});

  final VoidCallback onOwn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final options = ref.watch(appearanceProvider);
    final vault = ref.watch(vaultThemesProvider).value ?? const VaultThemes();
    final brightness = context.theme.colors.brightness;
    final own = pickedTheme(options.theme, vault).colors(themeBrightness(brightness))['primary'];
    return SwatchChoice<AccentColor>(
      id: 'theme-accent',
      icon: AppIcons.color,
      title: 'Accent',
      value: options.accent,
      values: [
        for (final a in AccentColor.values)
          // Red's neighbour, for who has it from before.
          if (a != AccentColor.rose || options.accent == a) a,
      ],
      own: AccentColor.base,
      label: (a) => switch (a) {
        AccentColor.custom when options.accentColor != null => hexOfArgb(options.accentColor!),
        _ => a.label,
      },
      color: (a) => switch (a) {
        AccentColor.base => own == null ? defaultLookAccent(brightness) : Color(own),
        AccentColor.custom => switch (options.accentColor) {
          final argb? => Color(argb),
          null => null,
        },
        _ => a.primary(brightness),
      },
      mark: (a) => a == AccentColor.custom ? AppIcons.add : null,
      onChanged: (a) => a == AccentColor.custom
          ? onOwn()
          : ref.read(appearanceProvider.notifier).change((o) => withAccent(o, a)),
    );
  }

  static Color defaultLookAccent(Brightness brightness) =>
      Color(defaultLook.colors(themeBrightness(brightness))['primary']!);
}

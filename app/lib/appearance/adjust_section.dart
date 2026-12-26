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
    final vault = ref.watch(vaultThemesProvider).value ?? const VaultThemes();
    final mode = themeBrightness(context.theme.colors.brightness);
    void change(ThemeOptions Function(ThemeOptions) f) => ref.read(appearanceProvider.notifier).change(f);
    final ownRadius = pickedTheme(options.theme, vault).radius ?? 1;
    final radius = doc.radius ?? 1;
    final changed = changedColors(options, mode).length;
    return SettingsSection(
      children: [
        _AccentRow(options: options, vault: vault, onOwn: onAccent),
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
        StepsRow<ThemeContrast>(
          compact: compact,
          id: 'theme-contrast',
          icon: FLucideIcons.contrast,
          title: 'Contrast',
          value: options.contrast,
          values: const [ThemeContrast.soft, ThemeContrast.normal, ThemeContrast.high],
          label: (c) => switch (c) {
            ThemeContrast.soft => 'Soft',
            ThemeContrast.normal => 'Normal',
            ThemeContrast.high => 'High',
          },
          onChanged: (c) => change((o) => o.copyWith(contrast: c)),
        ),
        SettingsChoice<double>(
          id: 'theme-roundness',
          icon: FLucideIcons.squareRoundCorner,
          title: 'Corners',
          value: radius,
          values: stepValues(roundnessSteps, ownRadius)
            ..addAll([if (radius != ownRadius && !roundnessSteps.any((s) => s.$1 == radius)) radius]),
          label: (v) => v == ownRadius ? 'Theme’s Own' : stepLabel(roundnessSteps, v),
          onChanged: (v) => change((o) => o.copyWith(custom: o.custom.withRadius(v == ownRadius ? null : v))),
        ),
      ],
    );
  }
}

/// The font a note is written in, by [doc] in [mode].
String noteFontName(ThemeDoc doc, ThemeBrightness mode) => doc.fontsIn(mode).note ?? DefaultFonts.sans;

/// The accent as dots: the theme's own, the hues, and one picked by hand.
class _AccentRow extends ConsumerWidget with FTileMixin {
  const _AccentRow({required this.options, required this.vault, required this.onOwn});

  final ThemeOptions options;
  final VaultThemes vault;
  final VoidCallback onOwn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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

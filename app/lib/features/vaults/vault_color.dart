import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:theme_files/theme_files.dart' show VaultThemes;

import '../../appearance/appearance.dart' show withAccent;
import '../../design/design.dart';
import '../../services/services.dart';

/// A vault's colour, its accent: one of the hues, or one of the user's (`argb` with
/// [AccentColor.custom]).
typedef VaultColor = ({AccentColor accent, int? argb});

/// The hues offered, in the order they are suggested to the next vault.
const _suggested = [
  AccentColor.blue,
  AccentColor.violet,
  AccentColor.green,
  AccentColor.orange,
  AccentColor.red,
  AccentColor.yellow,
];

/// The colour a new vault starts with: the first no listed vault has.
VaultColor suggestedVaultColor(WidgetRef ref) {
  final listed = {...?ref.read(vaultRegistryProvider).value?.vaults.map((v) => v.id)}
    ..remove(ref.read(addedVaultProvider)); // its own, the default until it is picked
  final taken = {
    for (final MapEntry(:key, :value) in ref.read(vaultAccentsPreference.provider).entries)
      if (listed.contains(key)) value.light,
  };
  final free = _suggested.where((a) => !taken.contains(a.primary(Brightness.light))).firstOrNull;
  return (accent: free ?? AccentColor.blue, argb: null);
}

/// A new vault's look as its file keeps it: the default theme with [color] as its accent.
Map<String, Object?> newVaultLook(VaultColor color) =>
    ThemeOptions(accent: color.accent, accentColor: color.argb).toVaultJson()
      ..removeWhere((_, value) => value == null);

/// The colours to pick a vault's from, as dots, the last one by hand.
class VaultColorChoice extends StatelessWidget {
  const VaultColorChoice({super.key, required this.value, required this.onChanged});

  final VaultColor value;
  final ValueChanged<VaultColor> onChanged;

  Future<void> _pickOwn(BuildContext context) async {
    final picked = await pickColor(
      context,
      title: 'Vault Color',
      initial: value.argb == null ? context.theme.colors.primary : Color(value.argb!),
    );
    if (picked != null) onChanged((accent: AccentColor.custom, argb: picked.toARGB32()));
  }

  @override
  Widget build(BuildContext context) => TileGroup(
    children: [
      SwatchChoice<AccentColor>(
        id: 'vault-color',
        title: 'Color',
        value: value.accent,
        values: [
          for (final a in AccentColor.values)
            if (a != AccentColor.base && a != AccentColor.rose) a, // rose: red's neighbour
        ],
        label: (a) => a == AccentColor.custom && value.argb != null ? hexOf(Color(value.argb!)) : a.label,
        color: (a) => a == AccentColor.custom
            ? (value.argb == null ? null : Color(value.argb!))
            : a.primary(context.theme.colors.brightness),
        mark: (a) => a == AccentColor.custom ? AppIcons.add : null,
        onChanged: (a) => a == AccentColor.custom ? _pickOwn(context) : onChanged((accent: a, argb: null)),
      ),
    ],
  );
}

/// [child] as the vault will look: the theme on screen with [color] for its accent, fading over as it
/// changes. Null: the theme as it is.
class VaultTint extends ConsumerWidget {
  const VaultTint({super.key, required this.color, required this.child});

  final VaultColor? color;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brightness = context.theme.colors.brightness;
    var data = context.theme;
    if (color case (:final accent, :final argb)) {
      final options = withAccent(ref.watch(appearanceProvider), accent, argb);
      final themes = ref.watch(vaultThemesProvider).value ?? const VaultThemes();
      final fonts = ref.watch(vaultFontsProvider).value ?? const <String>{};
      data = appTheme(
        options,
        brightness,
        defaultTargetPlatform,
        doc: resolveTheme(options, themes, fonts: fonts),
      );
    }
    return LookFade(
      look: (color, brightness),
      child: FBasicTheme(
        data: data,
        child: IconTheme.merge(
          data: IconThemeData(color: data.colors.foreground),
          child: child,
        ),
      ),
    );
  }
}

/// [options] with [color] for the accent.
ThemeOptions withVaultColor(ThemeOptions options, VaultColor color) =>
    withAccent(options, color.accent, color.argb);

import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:theme_files/theme_files.dart';

import '../services/closed_vault_look.dart';
import '../services/device_preferences.dart';
import '../services/open_vault.dart';
import '../services/vault_appearance.dart';
import '../services/vault_record.dart';
import '../services/vault_registry.dart';
import '../services/vault_themes.dart';
import 'theme_choice.dart';

// Each vault's own accent, open or not: the list of vaults draws every vault's picture in it
// (internal 1569).

/// A vault's accent in light and in dark mode.
typedef VaultAccent = ({Color light, Color dark});

VaultAccent _accentOf(ThemeDoc doc) =>
    (light: themeColors(doc, Brightness.light).primary, dark: themeColors(doc, Brightness.dark).primary);

/// The accent each vault had when it was last open here, by the vault's id: for a folder picked
/// in Files, which can't be read while it is closed.
final vaultAccentsPreference = Preference<Map<String, VaultAccent>>(
  'vault.accents',
  (saved) => {
    for (final MapEntry(:key, :value) in (Saved.map(saved) ?? const {}).entries)
      if (value case {'light': final String light, 'dark': final String dark})
        if ((parseHexColor(light), parseHexColor(dark)) case (final light?, final dark?))
          key: (light: Color(light), dark: Color(dark)),
  },
  encode: (accents) => {
    for (final MapEntry(:key, :value) in accents.entries)
      key: {'light': hexOfArgb(value.light.toARGB32()), 'dark': hexOfArgb(value.dark.toARGB32())},
  },
);

/// The open vault's accent, once its own look is read (until then the last vault's may show).
final _openAccentProvider = Provider<({String id, VaultAccent accent})?>((ref) {
  final id = ref.watch(openVaultProvider.select((s) => s.isLoading ? null : s.value?.record.id));
  final reading =
      ref.watch(vaultAppearanceProvider.select((s) => s.isLoading)) ||
      ref.watch(vaultThemesProvider.select((s) => s.isLoading));
  if (id == null || reading) return null;
  return (id: id, accent: _accentOf(ref.watch(themeDocProvider)));
});

/// Remembers the open vault's accent while it is watched (the app's root does), and drops those
/// of vaults no longer listed.
final vaultAccentKeeperProvider = Provider<void>((ref) {
  ref.listen(_openAccentProvider, (_, open) {
    if (open == null) return;
    final listed = {...?ref.read(vaultRegistryProvider).value?.vaults.map((v) => v.id), open.id};
    ref
        .read(devicePreferencesProvider.notifier)
        .change(
          (p) => p.withValue(vaultAccentsPreference, {
            for (final MapEntry(:key, :value) in p.get(vaultAccentsPreference).entries)
              if (listed.contains(key)) key: value,
            open.id: open.accent,
          }),
        )
        .ignore(); // a failure is reported (saveProblemsProvider)
  }, fireImmediately: true);
});

/// A listed vault's accent: from the look in its folder where that can be read while it is closed,
/// else as it was when last open here; null when neither is known.
final vaultAccentProvider = Provider.autoDispose.family<VaultAccent?, VaultRecord>((ref, record) {
  final remembered = ref.watch(vaultAccentsPreference.provider)[record.id];
  final kept = ref.watch(closedVaultLookProvider(record)).value;
  if (kept == null) return remembered;
  return _accentOf(resolveTheme(const ThemeOptions().withVaultLook(kept.look), kept.themes));
});

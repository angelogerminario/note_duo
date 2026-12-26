import 'package:duo_ui/duo_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:theme_files/theme_files.dart';

import '../services/device_preferences.dart';
import '../services/open_vault.dart';
import '../services/vault_appearance.dart';
import '../services/vault_fonts.dart';
import '../services/vault_themes.dart';

/// The theme on screen, every value filled in (`resolveTheme`): the picked theme (built in or
/// the open vault's) with the accent and the user's changes. A vault's theme shows the default
/// until the vault's themes are read, and its fonts the default ones until the vault's are
/// loaded.
final themeDocProvider = Provider<ThemeDoc>(
  (ref) => resolveTheme(
    ref.watch(appearanceProvider),
    ref.watch(vaultThemesProvider).value ?? const VaultThemes(),
    fonts: ref.watch(vaultFontsProvider).value ?? const {},
  ),
);

/// The theme options the user picked (Settings › Appearance). The look (mode, theme,
/// accent) is the open vault's (`.noteduo/appearance.json`, [vaultAppearanceProvider]: every
/// device that opens the vault shows it); the size is the device's. The device preferences
/// ([devicePreferencesProvider]: Application Support, never the vault) keep the whole of it,
/// the vault's look copied in as it comes: that is what shows before a vault opens and while
/// its look is read, and when they can't be read the defaults. A vault without a look of its
/// own shows the default one, never the last vault's (internal 1219).
final appearanceProvider = NotifierProvider<Appearance, ThemeOptions>(Appearance.new);

class Appearance extends Notifier<ThemeOptions> {
  @override
  ThemeOptions build() {
    // Only the theme's part of the preferences: folding a section doesn't come here.
    final device = ref.watch(
      devicePreferencesProvider.select((s) => _onDevice(s.value ?? const DevicePreferences())),
    );
    final open = ref.watch(openVaultProvider.select((s) => s.value != null));
    final vault = ref.watch(vaultAppearanceProvider);
    final look = vault.value ?? (open && !vault.isLoading ? const <String, Object?>{} : null);
    if (look == null) return device;
    final options = device.withVaultLook(look);
    // The vault's look, from here or another device: kept on this one too, so that the next
    // launch starts with it before the vault opens; merged as it is saved (after this build:
    // `change` runs its edits in turn), with the size the preferences have then (they may
    // still be loading here). Saved once: the copy makes `device` equal to `options`.
    if (options != device) _keepVaultLook(look);
    return options;
  }

  void _keepVaultLook(Map<String, Object?> look) => ref
      .read(devicePreferencesProvider.notifier)
      .change((p) => p.withValue(_themePreference, _onDevice(p).withVaultLook(look).toJson()))
      .ignore(); // a failure is reported (saveProblemsProvider)

  static ThemeOptions _onDevice(DevicePreferences saved) => switch (saved.get(_themePreference)) {
    final theme? => ThemeOptions.fromJson(theme),
    null => _fromEarlierVersion(saved),
  };

  void _keepOnDevice(ThemeOptions options) => ref
      .read(devicePreferencesProvider.notifier)
      .set(_themePreference, options.toJson())
      .ignore(); // a failure is reported (saveProblemsProvider)

  /// Shows [change] of the options now and keeps them: the look in the open vault, the whole
  /// on the device for the next launch.
  void change(ThemeOptions Function(ThemeOptions) change) {
    final options = change(state);
    state = options;
    _keepOnDevice(options);
    ref.read(vaultAppearanceProvider.notifier).save(options.toVaultJson()).ignore(); // reported
  }

  /// Shows [change] of the options without keeping it (a colour under a finger, a theme being tried)
  /// until [change] keeps it.
  void show(ThemeOptions Function(ThemeOptions) change) => state = change(state);
}

/// The theme options on this device (`ThemeOptions.toJson`, the mode in them); null: none chosen.
const _themePreference = Preference<Map<String, Object?>?>('appearance.theme', Saved.map);

/// Before the theme options, the app kept a mode and one scheme: a base, or one of shadcn's
/// legacy colored schemes (now that accent). Read until the options are saved.
ThemeOptions _fromEarlierVersion(DevicePreferences saved) {
  final scheme = saved.get(const Preference('colorScheme', Saved.text));
  return ThemeOptions.fromJson({
    'mode': saved.get(const Preference('appearanceMode', Saved.text)),
    'accent': scheme,
  });
}

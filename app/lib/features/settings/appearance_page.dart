import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../appearance/appearance.dart';
import '../../design/design.dart';
import '../../services/services.dart';
import 'device_section.dart';
import 'settings_pages.dart';

/// Settings › Appearance: the mode, the themes, what can be changed on the one in use (its text, its
/// colours and an accent of one's own on pages of their own), this device's sizes, Reset. On a phone
/// ([compact]) the themes are a shelf, a setting is one line, and this device's have their own page.
class AppearanceSettings extends ConsumerWidget {
  const AppearanceSettings({super.key, required this.compact, required this.open, required this.openColor});

  final bool compact;
  final ValueChanged<SettingsPage> open;

  /// Opens a colour by its key.
  final ValueChanged<String> openColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final options = ref.watch(appearanceProvider);
    final readOnly = ref.watch(openVaultProvider.select((s) => s.value?.readOnly));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.gap * (compact ? 2 : 3),
      children: [
        if (compact) const ModeBar() else const SettingsSection(children: [ModeRow()]),
        SettingsBlock(
          title: 'Theme',
          action: const ThemeButtons(),
          footer: readOnly == true ? 'Read-only vault. Changes stay on this device.' : null,
          child: ThemeGrid(shelf: compact),
        ),
        AdjustSection(
          compact: compact,
          onText: () => open(SettingsPage.text),
          onColors: () => open(SettingsPage.colors),
          onAccent: () => openColor(accentKey),
        ),
        if (!compact) const DeviceSection(title: 'This Device', compact: false),
        SettingsSection(
          children: [
            if (compact)
              SettingsLink(
                key: const Key('theme-device'),
                icon: SettingsPage.device.icon,
                title: SettingsPage.device.title,
                value: options.scale == ScaleChoice.x100 ? null : options.scale.label,
                onPressed: () => open(SettingsPage.device),
              ),
            if (options.changed) const UndoAllRow(),
            FTile(
              key: const Key('theme-reset'),
              enabled: options != const ThemeOptions(),
              prefix: const Icon(FLucideIcons.rotateCcw),
              title: const Text('Reset to Defaults'),
              onPress: options == const ThemeOptions()
                  ? null
                  : () => changeLook(context, ref, 'Appearance reset', (_) => const ThemeOptions()),
            ),
          ],
        ),
      ],
    );
  }
}

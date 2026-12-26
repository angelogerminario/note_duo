import 'package:flutter/widgets.dart';

import '../design/design.dart';
import '../features/gallery/design_gallery.dart';
import '../features/settings/settings.dart';
import '../features/vaults/vault_switcher.dart';
import '../services/services.dart';

/// The vault list in a panel (a bottom drawer on phones, a window on a big screen), or its Add
/// Vault page when [adding]; it closes after a switch or an add.
void openVaultsPanel(BuildContext context, {bool adding = false}) => openScrollingPanel<void>(
  context,
  title: 'Vaults',
  (close) => VaultSwitcher(onOpened: close, adding: adding),
);

/// Settings, with what it opens elsewhere: the design gallery.
void openAppSettings(BuildContext context, [SettingsPage? page]) {
  final navigator = Navigator.of(context);
  openSettings(
    context,
    SettingsLinks(
      openGallery: () =>
          navigator.push(screenRoute<void>(builder: (_) => const DesignGallery(buildStamp: buildStamp))),
    ),
    page,
  );
}

/// Settings as a header button (the vault list before a vault opens; in a vault it is a row of
/// Notes' sidebar).
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key});

  @override
  Widget build(BuildContext context) => ChromeButton(
    key: const Key('open-settings'),
    icon: AppIcons.settings,
    semanticsLabel: 'Settings',
    size: TopBand.rowButton,
    onPress: () => openAppSettings(context),
  );
}

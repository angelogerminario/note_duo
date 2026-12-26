import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../features/vaults/vault_switcher.dart';
import '../features/vaults/welcome_page.dart';
import '../git_ui/key_entry.dart';
import '../platform/system_words.dart';
import '../services/services.dart';
import '../shell/app_menus.dart';
import '../shell/mac_menu_bar.dart';
import '../shell/status_bar_axis.dart';
import '../shell/workspace_screen.dart';
import 'update_notice.dart';
import 'vault_lock_guard.dart';

/// What the app shows for the open vault: a spinner while it opens, the first-launch choice
/// when there is no vault yet, its colour to pick when it was just added without a look, the failure with the other vaults when it can't be opened, and
/// the key when it is encrypted and the key isn't on this device, and the vault's home when it
/// is open. A switch to another vault rebuilds everything under it.
class VaultGate extends ConsumerWidget {
  const VaultGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Data Protection follows the open vault's encryption (ENCRYPTION.md "Locked iPhones and iPads").
    ref.listen(vaultProtectionProvider, (_, _) {});
    return switch (ref.watch(openVaultProvider)) {
      AsyncData(value: final session?) => switch (ref.watch(vaultNeedsColorProvider)) {
        // Without a key: first launch's becomes it (two menu bars in one frame break the Mac's).
        true => _Welcome(
          child: VaultColorPage(key: ValueKey(session.record.id), vault: session.record),
        ),
        null => const StatusBarAxis(child: _OpeningScreen()),
        false => VaultLockGuard(
          child: UpdateNotice(
            child: WorkspaceScreen(key: ValueKey(session), session: session),
          ),
        ),
      },
      AsyncData() => const _Welcome(child: FirstLaunch()),
      AsyncError(error: final VaultLocked locked) => StatusBarAxis(child: LockedVaultScreen(locked: locked)),
      AsyncError(:final error) => StatusBarAxis(child: OpenFailedScreen(error: error)),
      _ => const StatusBarAxis(child: _OpeningScreen()),
    };
  }
}

class _OpeningScreen extends StatelessWidget {
  const _OpeningScreen();

  @override
  Widget build(BuildContext context) => const FScaffold(
    child: Center(child: FCircularProgress(key: Key('vault-opening'))),
  );
}

/// A page of the gate: its header (the app's name, Settings at its end), and [children] in a centred,
/// scrolling column; on the Mac, the menu bar with the app's menu.
class _GatePage extends StatelessWidget {
  const _GatePage({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final pad = context.tokens.padding;
    return MacMenuBar(
      onSettings: () => openAppSettings(context),
      child: FScaffold(
        childPad: false,
        header: const BandHeader(title: 'Note Duo', suffixes: [SettingsButton()]),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(pad) + MediaQuery.paddingOf(context).copyWith(top: 0),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
        ),
      ),
    );
  }
}

/// Settings at the end of the band, no bar under it.
class _BareHeader extends StatelessWidget {
  const _BareHeader();

  @override
  Widget build(BuildContext context) => Padding(
    padding: TopBand.paddingOf(context) + const EdgeInsets.symmetric(horizontal: TopBand.margin),
    child: SizedBox(
      height: TopBand.rowHeightOf(context),
      child: const Align(alignment: AlignmentDirectional.centerEnd, child: SettingsButton()),
    ),
  );
}

/// Try Again: open the vault to open at launch once more.
class _TryAgain extends ConsumerWidget {
  const _TryAgain({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => FButton(
    variant: .outline,
    prefix: const Icon(AppIcons.sync),
    onPress: () => ref.invalidate(openVaultProvider),
    child: const Text('Try Again'),
  );
}

/// A page with a picture ([FirstLaunch], [VaultColorPage]) and Settings on the band's line over it; on
/// the Mac, the menu bar with the app's menu.
class _Welcome extends StatelessWidget {
  const _Welcome({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => StatusBarAxis(
    child: MacMenuBar(
      onSettings: () => openAppSettings(context),
      child: Stack(
        children: [
          Positioned.fill(child: child),
          const Positioned(top: 0, left: 0, right: 0, child: _BareHeader()),
        ],
      ),
    ),
  );
}

/// The vault to open at launch can't be opened (its folder is gone or unreachable): say why,
/// try again, or open another one. The choice is kept, so it opens again once the folder is back.
class OpenFailedScreen extends ConsumerWidget {
  const OpenFailedScreen({super.key, required this.error});

  final Object error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gap = context.tokens.gap;
    final name = ref.watch(vaultRegistryProvider).value?.current?.name;
    return _GatePage(
      children: [
        ErrorAlert(
          key: const Key('vault-open-failed'),
          title: name == null ? 'The vault didn’t open' : '“$name” didn’t open',
          message: describeVaultError(error),
        ),
        SizedBox(height: gap * 1.5),
        const _TryAgain(),
        SizedBox(height: gap * 3),
        const VaultSwitcher(),
      ],
    );
  }
}

/// The vault to open is encrypted and its key isn't on this device: the recovery phrase or the key
/// file opens it; or open another vault.
class LockedVaultScreen extends ConsumerWidget {
  const LockedVaultScreen({super.key, required this.locked});

  final VaultLocked locked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gap = context.tokens.gap;
    final name = ref.watch(vaultRegistryProvider).value?.current?.name;
    return _GatePage(
      children: [
        Text(
          name == null ? 'This vault is encrypted' : '“$name” is encrypted',
          key: const Key('vault-locked'),
          style: context.text.title,
        ),
        SizedBox(height: gap),
        Text(
          'Its key isn’t on this device yet. Enter the recovery phrase you wrote down, or choose the '
          'vault’s key file.${SystemWords.here.syncsKeys ? ' If the key is in iCloud Keychain, try again once it has synced.' : ''}',
          style: context.text.mutedSm.copyWith(height: 1.4),
        ),
        SizedBox(height: gap * 2),
        KeyEntry(submitTitle: 'Unlock', onKey: ref.read(openVaultProvider.notifier).unlock),
        SizedBox(height: gap * 1.5),
        const _TryAgain(key: Key('vault-locked-retry')),
        SizedBox(height: gap * 3),
        const VaultSwitcher(),
      ],
    );
  }
}

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_index/vault_index.dart' show IndexProgress;

import '../../design/design.dart';
import '../../git_ui/encryption_page.dart';
import '../../git_ui/sync_words.dart';
import '../../git_ui/vault_mood.dart';
import '../../platform/device_auth.dart';
import '../../services/services.dart';

// The open vault in Settings: a line saying which it is, and a row per page that belongs to it,
// each with its state at its end.

/// The open vault, small: its picture, name, and on one line its place and what it holds. Switching
/// is on Home and in the sidebar, by the vault's name.
class VaultCard extends ConsumerWidget {
  const VaultCard({super.key, required this.session});

  final VaultSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final record = session.record, mood = ref.watch(vaultMoodProvider);
    final tokens = context.tokens;
    return Row(
      key: const Key('settings-vault'),
      spacing: tokens.gap * 1.5,
      children: [
        ExcludeSemantics(
          child: VaultPicture(record, size: 32 * tokens.scaling, mood: mood?.cat ?? CatMood.calm),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: tokens.gap,
                runSpacing: tokens.gap / 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(header: true, child: Text(record.name, style: context.text.md.semiBold)),
                  if (session.readOnly) const ReadOnlyBadge(),
                ],
              ),
              VaultContents(after: vaultPlace(record)),
            ],
          ),
        ),
      ],
    );
  }
}

/// "N notes · M files" from the index, [after] before them, or the index's progress while it scans.
class VaultContents extends ConsumerWidget {
  const VaultContents({super.key, this.after});

  final String? after;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(indexProgressProvider).value ?? IndexProgress.idle;
    final contents = ref.watch(vaultContentsProvider).value;
    final what = !progress.isIdle
        ? 'Indexing… ${progress.total == 0 ? 0 : (progress.done / progress.total * 100).clamp(0, 100).round()}%'
        : contents == null
        ? '…'
        : contentsWords(contents.notes, contents.files);
    return Text([?after, what].join(' · '), key: const Key('settings-contents'), style: context.text.mutedXs);
  }
}

/// A git vault's sync, as the status line says; Off for another vault (its page connects it).
class GitSyncLink extends ConsumerWidget with FTileMixin {
  const GitSyncLink({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(syncStateProvider).value;
    if (s == null) {
      return SettingsLink(
        key: const Key('settings-connect-git'),
        icon: FLucideIcons.gitBranch,
        title: 'Sync',
        value: 'Off',
        onPressed: onPressed,
      );
    }
    return SettingsLink(
      key: const Key('settings-git'),
      icon: FLucideIcons.gitBranch,
      title: 'Sync',
      detail: syncStatusLine(s, DateTime.now()),
      onPressed: onPressed,
    );
  }
}

/// The vault's encryption, git's or the folder's, as a word; "Later" for a vault that can't
/// be encrypted.
class EncryptionLink extends ConsumerWidget with FTileMixin {
  const EncryptionLink({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    SettingsLink link(String value) => SettingsLink(
      key: const Key('settings-encryption'),
      icon: AppIcons.encrypted,
      title: 'Encryption',
      value: value,
      onPressed: onPressed,
    );
    if (ref.watch(syncStateProvider).value case final s?) {
      return link(encryptionStatusWord(encryptionStatusOf(s)));
    }
    final local = ref.watch(openVaultProvider.select((v) => v.value?.encryption));
    if (local == null) return const SettingsLater(icon: AppIcons.encrypted, title: 'Encryption');
    return ValueListenableBuilder(
      valueListenable: local.state,
      builder: (_, s, _) => link(localEncryptionWord(s)),
    );
  }
}

/// Lock with Face ID (Touch ID on a Mac): its delay, or Off.
class LockLink extends ConsumerWidget with FTileMixin {
  const LockLink({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biometry = ref.watch(biometryProvider).value ?? Biometry.none;
    final settings = ref.watch(vaultLockProvider.select((s) => s.settings));
    return SettingsLink(
      key: const Key('settings-vault-lock'),
      icon: biometryIcon(biometry),
      title: 'Vault Lock',
      value: settings.isEnabled ? lockDelayName(settings.requireAfter) : 'Off',
      onPressed: onPressed,
    );
  }
}

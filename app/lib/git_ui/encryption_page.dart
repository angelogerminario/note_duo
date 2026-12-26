import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:git_crypt/git_crypt.dart';
import 'package:sync/sync.dart';

import '../design/design.dart';
import '../platform/key_files.dart';
import '../platform/system_words.dart';
import '../services/services.dart';
import 'encryption_target.dart';
import 'encryption_words.dart';
import 'recovery_phrase_views.dart';
import 'turn_on_encryption.dart';
import 'unlock_vault.dart';

/// Whether the open git vault is encrypted.
enum EncryptionStatus { off, on, locked }

EncryptionStatus encryptionStatusOf(SyncState s) => s.problem is SyncEncryptionLocked
    ? EncryptionStatus.locked
    : s.isEncrypted
    ? EncryptionStatus.on
    : EncryptionStatus.off;

String encryptionStatusWord(EncryptionStatus status) => switch (status) {
  EncryptionStatus.off => 'Off',
  EncryptionStatus.on => 'On',
  EncryptionStatus.locked => 'Locked on this device',
};

String localEncryptionWord(LocalEncryptionState s) => switch (s.phase) {
  LocalEncryptionPhase.off => 'Off',
  LocalEncryptionPhase.on => 'On',
  LocalEncryptionPhase.encrypting => 'Encrypting…',
  LocalEncryptionPhase.decrypting => 'Decrypting…',
};

enum _Side { main, turnOn, unlock }

/// Settings › Current Vault › Encryption: its state, the key (its phrase, a key file to export),
/// turning it on or off; a git vault's unlocking, a local vault's progress and the files other apps
/// added.
class EncryptionPage extends ConsumerStatefulWidget {
  const EncryptionPage({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<EncryptionPage> createState() => _EncryptionPageState();
}

class _EncryptionPageState extends ConsumerState<EncryptionPage> with BusyState {
  var _side = _Side.main;
  VaultKeyRecord? _record;
  var _showPhrase = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    unawaited(_loadKey());
  }

  /// The open vault's: its git sync, else its local encryption.
  EncryptionTarget? _target() {
    final sync = ref.read(vaultSyncProvider);
    if (sync != null) return GitEncryptionTarget(sync);
    final local = ref.read(openVaultProvider).value?.encryption;
    return local == null ? null : LocalEncryptionTarget(local);
  }

  Future<void> _loadKey() async {
    final record = await _target()?.key();
    if (mounted) setState(() => _record = record);
  }

  Future<void> _run(Future<void> Function() action) {
    setState(() => _notice = null);
    return runBusy(action, describe: describeKeyError);
  }

  Future<void> _turnOff(EncryptionTarget target, {required bool git}) async {
    final sure = await askConfirm(
      context,
      id: 'encryption-off',
      title: 'Turn off encryption?',
      message: git
          ? 'Uploads every file again without encryption. Anyone who can open the repository can '
                'read them. Older versions stay encrypted, and the key stays on this device so you can '
                'still open them.'
          : 'Rewrites every file without encryption so other apps can open them.',
      action: 'Turn Off Encryption',
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _run(() async {
      await target.turnOff();
      await _loadKey();
    });
  }

  Future<void> _export(VaultKeyRecord record, String vaultName) async {
    final sure = await askConfirm(
      context,
      id: 'encryption-export',
      title: 'Export the key?',
      message:
          'The key file opens this vault, the same as the recovery phrase. Keep it somewhere only you '
          'can reach, not inside the vault.',
      action: 'Export',
    );
    if (!sure || !mounted || !await _confirmed('Export the vault’s key') || !mounted) return;
    await _run(() async {
      final saved = await ref.read(keyFilesProvider).save('$vaultName key', record.key.keyFile);
      if (saved && mounted) setState(() => _notice = 'The key file was exported.');
    });
  }

  /// With the vault lock on, Face ID or the passcode comes before the key.
  Future<bool> _confirmed(String reason) async {
    final ok = await ref.read(vaultLockProvider.notifier).confirm(reason);
    if (!ok && mounted) setState(() => _notice = 'Couldn’t confirm it’s you.');
    return ok;
  }

  Future<void> _showKey() async {
    setState(() => _notice = null);
    if (await _confirmed('Show the recovery phrase') && mounted) setState(() => _showPhrase = true);
  }

  void _main() {
    setState(() => _side = _Side.main);
    unawaited(_loadKey());
  }

  @override
  Widget build(BuildContext context) {
    final vaultName = ref.watch(openVaultProvider.select((v) => v.value?.record.name)) ?? 'Vault';
    final sync = ref.watch(vaultSyncProvider);
    if (sync != null) {
      final state = ref.watch(syncStateProvider).value;
      if (state == null) return const SizedBox.shrink();
      return _sides(GitEncryptionTarget(sync), vaultName, encryptionStatusOf(state));
    }
    final local = ref.watch(openVaultProvider.select((v) => v.value?.encryption));
    if (local == null) return Text('This vault can’t be encrypted.', style: context.text.mutedSm);
    return ValueListenableBuilder(
      valueListenable: local.state,
      builder: (context, s, _) => _sides(
        LocalEncryptionTarget(local),
        vaultName,
        s.phase == LocalEncryptionPhase.off ? EncryptionStatus.off : EncryptionStatus.on,
        local: s,
      ),
    );
  }

  Widget _sides(
    EncryptionTarget target,
    String vaultName,
    EncryptionStatus status, {
    LocalEncryptionState? local,
  }) => LightMorphPages(
    child: KeyedSubtree(
      key: ValueKey(_side),
      child: switch (_side) {
        _Side.turnOn => TurnOnEncryption(target: target, vaultName: vaultName, onClose: _main),
        _Side.unlock => UnlockVault(onBack: _main, onUnlocked: _main),
        _Side.main => _page(context, target, status, vaultName, local: local),
      },
    ),
  );

  Widget _page(
    BuildContext context,
    EncryptionTarget target,
    EncryptionStatus status,
    String vaultName, {
    LocalEncryptionState? local,
  }) {
    final gap = context.tokens.gap;
    final record = _record;
    final git = target.isGit;
    final converting = local?.isConverting ?? false;
    final fixed = target is LocalEncryptionTarget && target.encryption.fixed;
    final (icon, title, detail) = switch (status) {
      _ when converting => (
        FLucideIcons.loaderCircle,
        local!.phase == LocalEncryptionPhase.decrypting ? 'Decrypting' : 'Encrypting',
        'Keep Note Duo open until this finishes.',
      ),
      EncryptionStatus.off => (
        FLucideIcons.lockOpen,
        'Not Encrypted',
        git ? 'Files in the repository aren’t encrypted.' : 'Files in the folder aren’t encrypted.',
      ),
      EncryptionStatus.on => (
        AppIcons.encrypted,
        'Encrypted',
        git
            ? 'Notes are encrypted before they’re uploaded. On this device they open normally.'
            : 'Every file is encrypted in the folder. Names stay readable.',
      ),
      EncryptionStatus.locked => (
        FLucideIcons.lockKeyhole,
        'Locked on This Device',
        'Sync is paused until this vault’s key is on this device.',
      ),
    };
    final muted = context.text.mutedNote.copyWith(height: 1.4);
    return KeyedSubtree(
      key: const Key('encryption-page'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap * 1.5,
        children: [
          PanelTitle('Encryption', onBack: widget.onBack),
          SettingsSection(
            children: [
              SettingsText(
                key: Key(converting ? 'encryption-converting' : 'encryption-${status.name}'),
                icon: icon,
                text: title,
                detail: detail,
              ),
            ],
          ),
          if (status == EncryptionStatus.on && !converting && !ref.watch(vaultProtectionProvider))
            Text(
              key: const Key('encryption-unprotected'),
              fixed
                  ? 'iOS doesn’t lock a picked folder’s files while the phone is locked. '
                        'The files are still encrypted.'
                  : 'This folder’s storage provider doesn’t let iOS lock its files while the phone is locked. '
                        'The files are still encrypted.',
              style: muted,
            ),
          if (problem case final error?) ErrorAlert(title: 'Couldn’t change encryption', message: error),
          if (_notice case final notice?) Text(notice, style: muted),
          if (target.progress case final progress? when converting) ConversionProgress(progress),
          if (fixed)
            Text(
              'Other apps use this folder’s files too, so encryption can’t be turned on or off here.',
              style: muted,
            ),
          ...switch (status) {
            _ when converting => const <Widget>[],
            EncryptionStatus.off => [
              if (!fixed)
                FButton(
                  key: const Key('encryption-turn-on'),
                  prefix: const Icon(AppIcons.encrypted),
                  onPress: () => setState(() => _side = _Side.turnOn),
                  child: const Text('Turn On Encryption…'),
                ),
            ],
            EncryptionStatus.locked => [
              FButton(
                key: const Key('encryption-unlock'),
                prefix: const Icon(FLucideIcons.keyRound),
                onPress: () => setState(() => _side = _Side.unlock),
                child: const Text('Unlock…'),
              ),
              Text(
                'This vault was encrypted on another device. Enter its recovery phrase or import its key '
                'file.${SystemWords.here.syncsKeys ? ' If the key is in iCloud Keychain, it’s found on its own once it has synced to this device.' : ''}',
                style: muted,
              ),
            ],
            EncryptionStatus.on => [
              ..._keySection(record, vaultName, git: git),
              if (target case LocalEncryptionTarget(:final encryption) when local!.unencrypted.isNotEmpty)
                ..._unencrypted(local.unencrypted.length, fixed ? null : encryption.encryptNewFiles),
              if (fixed)
                const SizedBox.shrink()
              else
                FButton(
                  key: const Key('encryption-turn-off'),
                  variant: .destructive,
                  prefix: busy ? const ButtonSpinner() : null,
                  onPress: busy ? null : () => _turnOff(target, git: git),
                  child: const Text('Turn Off Encryption…'),
                ),
            ],
          },
        ],
      ),
    );
  }

  /// Files other apps put in an encrypted folder; [encrypt] them now (null: read-only).
  List<Widget> _unencrypted(int count, Future<void> Function()? encrypt) => [
    FAlert(
      key: const Key('encryption-unencrypted'),
      icon: const Icon(FLucideIcons.fileWarning),
      title: Text(count == 1 ? '1 file not encrypted' : '$count files not encrypted'),
      subtitle: const Text(
        'Files added by other apps aren’t encrypted until Note Duo opens the vault.',
        style: TextStyle(height: 1.4),
      ),
    ),
    if (encrypt != null)
      FButton(
        key: const Key('encryption-encrypt-now'),
        variant: .outline,
        onPress: busy ? null : () => _run(encrypt),
        child: const Text('Encrypt Now'),
      ),
  ];

  List<Widget> _keySection(VaultKeyRecord? record, String vaultName, {required bool git}) => [
    SettingsSection(
      title: 'Key',
      footer: keyFooter(record, git: git),
      children: [
        SettingsValue(
          icon: FLucideIcons.keyRound,
          title: record?.phrase != null ? 'Recovery phrase' : 'Key file',
          detail: record?.fingerprint ?? 'Not on this device',
        ),
      ],
    ),
    if (record?.phrase case final phrase?)
      if (_showPhrase) ...[
        PhraseGrid(words: phrase.words),
        Text('Anyone with these words can read this vault.', style: context.text.mutedNote),
        FButton(
          key: const Key('encryption-hide-phrase'),
          variant: .outline,
          prefix: const Icon(AppIcons.hide),
          onPress: () => setState(() => _showPhrase = false),
          child: const Text('Hide'),
        ),
      ] else
        FButton(
          key: const Key('encryption-show-phrase'),
          variant: .outline,
          prefix: const Icon(AppIcons.show),
          onPress: () => unawaited(_showKey()),
          child: const Text('Show Recovery Phrase…'),
        ),
    if (record != null)
      FButton(
        key: const Key('encryption-export'),
        variant: .outline,
        prefix: const Icon(FLucideIcons.fileKey),
        onPress: () => _export(record, vaultName),
        child: const Text('Export Key File…'),
      ),
  ];
}

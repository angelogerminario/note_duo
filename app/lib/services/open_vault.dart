import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:git_crypt/git_crypt.dart' show VaultKeyRecord;
import 'package:sync/sync.dart' show GitProgressCallback, GitVaultRequest, WrongVaultKey;
import 'package:vault/vault.dart' show VaultItemKind;
import 'package:vault_index/vault_index.dart';

import '../platform/device_auth.dart';
import 'added_vault.dart';
import 'device_preferences.dart';
import 'git/vault_keys.dart';
import 'local_encryption.dart';
import 'vault_lock.dart';
import 'vault_record.dart';
import 'vault_registry.dart';
import 'vault_session.dart';

/// The open vault: null before the first vault is made (first launch), an error when the
/// vault to open at launch can't be opened (its folder is gone). Everything that reads notes
/// or the index goes through it.
final openVaultProvider = AsyncNotifierProvider<OpenVault, VaultSession?>(OpenVault.new, retry: noRetry);

class OpenVault extends AsyncNotifier<VaultSession?> {
  VaultSession? _session;
  Future<void> _tail = Future.value();

  /// Sessions still closing, by vault id: reopening one waits for its index to close.
  final _closing = <String, Future<void>>{};

  @override
  Future<VaultSession?> build() async {
    // On a rebuild (try again) or when the app's container goes, the open vault closes.
    ref.onDispose(() {
      final open = _session;
      _session = null;
      if (open != null) unawaited(open.close());
    });
    final record = (await ref.read(vaultRegistryProvider.future)).current;
    if (record == null) return null;
    final session = await (await ref.read(vaultHostProvider.future)).open(record);
    if (!ref.mounted) {
      await session.close();
      return null;
    }
    _session = session;
    if (session.record != record) {
      await ref.read(vaultRegistryProvider.notifier).replace(session.record);
    }
    return session;
  }

  /// Switches to [record]. The new vault opens first, so one that can't be opened leaves the open
  /// vault as it is; then it becomes the vault to open at launch and the old one closes in the
  /// background. An encrypted vault whose key isn't on this device closes the open one and asks for
  /// the key ([VaultWaits] as the state). Switches run one at a time.
  Future<void> open(VaultRecord record) => _serial(() async {
    if (_session?.record.id == record.id) return;
    await _closing[record.id];
    final VaultSession next;
    try {
      next = await (await ref.read(vaultHostProvider.future)).open(record);
    } on VaultWaits catch (waits, stack) {
      if (!ref.mounted) return;
      final previous = _session;
      _session = null;
      state = AsyncError(waits, stack);
      await ref.read(vaultRegistryProvider.notifier).setCurrent(record);
      if (previous != null) _closeInBackground(previous);
      return;
    }
    if (!ref.mounted) return next.close();
    final previous = _session;
    _session = next;
    state = AsyncData(next);
    await ref.read(vaultRegistryProvider.notifier).setCurrent(next.record);
    if (previous != null) _closeInBackground(previous);
  });

  void _closeInBackground(VaultSession session) {
    final id = session.record.id;
    late final Future<void> closing;
    closing = session.close().catchError((Object _) {}).whenComplete(() {
      if (identical(_closing[id], closing)) _closing.remove(id);
    });
    _closing[id] = closing;
  }

  /// The vault to open is locked ([VaultLocked]): saves [key] when it is that vault's, then
  /// opens it. [WrongVaultKey] when it isn't.
  Future<void> unlock(VaultKeyRecord key) => _serial(() async {
    final locked = state.error;
    if (locked is! VaultLocked) return;
    if (key.fingerprint != locked.marker.keyFingerprint) throw const WrongVaultKey();
    await ref.read(vaultKeyStoreProvider).save(key);
    final record = (await ref.read(vaultRegistryProvider.future)).current;
    if (record == null) return;
    final session = await (await ref.read(vaultHostProvider.future)).open(record);
    if (!ref.mounted) return session.close();
    _session = session;
    state = AsyncData(session);
  });

  /// The vault to open has another encryption than this device remembers ([VaultEncryptionChanged]):
  /// [keep] the one remembered, or take the folder's; then it opens.
  Future<void> settleEncryption({required bool keep}) => _serial(() async {
    if (state.error is! VaultEncryptionChanged) return;
    final record = (await ref.read(vaultRegistryProvider.future)).current;
    if (record == null) return;
    final host = await ref.read(vaultHostProvider.future);
    await host.settleEncryption(record, keep: keep);
    try {
      final session = await host.open(record);
      if (!ref.mounted) return await session.close();
      _session = session;
      state = AsyncData(session);
    } on VaultWaits catch (waits, stack) {
      if (ref.mounted) state = AsyncError(waits, stack);
    }
  });

  /// Opens [record], just added from a folder or a repository: one without a look of its own is given
  /// a colour first ([vaultNeedsColorProvider]; said before it opens, so it doesn't show meanwhile).
  Future<void> _openAdded(VaultRecord record) {
    ref.read(addedVaultProvider.notifier).set(record.id);
    return open(record);
  }

  /// Clones a repository into a new git vault and opens it.
  Future<void> cloneGit(GitVaultRequest request, {GitProgressCallback? progress}) async {
    final host = await ref.read(vaultHostProvider.future);
    await _openAdded(await host.cloneGit(request, progress: progress));
  }

  /// Connects the open vault to a repository and opens it as a git vault: the same vault
  /// reopened, or the copy of a picked folder (the folder stays on the list).
  Future<void> connectGit(GitVaultRequest request, {GitProgressCallback? progress}) async {
    final current = _session?.record;
    if (current == null) return;
    final host = await ref.read(vaultHostProvider.future);
    final connected = await host.connectGit(current, request, vault: _session?.vault, progress: progress);
    if (connected.id == current.id) return _reopen(connected);
    await open(connected);
  }

  /// Stops syncing the open git vault and removes git from it: it reopens as a built-in
  /// vault, the notes as they are.
  Future<void> disconnectGit() async {
    final current = _session?.record;
    if (current == null || current.kind != VaultKind.git) return;
    final host = await ref.read(vaultHostProvider.future);
    await _reopen(current, change: host.disconnectGit);
  }

  /// Closes the open vault, then opens [record] (the same vault as another kind), after
  /// [change] (made while it's closed) when given. The registry keeps the new record.
  Future<void> _reopen(VaultRecord record, {Future<VaultRecord> Function(VaultRecord)? change}) =>
      _serial(() async {
        final previous = _session;
        _session = null;
        if (previous != null) await previous.close();
        final next = change == null ? record : await change(record);
        final session = await (await ref.read(vaultHostProvider.future)).open(next);
        if (!ref.mounted) return session.close();
        _session = session;
        state = AsyncData(session);
        await ref.read(vaultRegistryProvider.notifier).replace(session.record);
      });

  /// Makes a built-in vault named [name] and opens it, with [look] as its own
  /// (`.noteduo/appearance.json`); [mockNotes] fills it with the test vault first (developer option).
  Future<void> createBuiltIn(String name, {bool mockNotes = false, Map<String, Object?>? look}) async {
    final host = await ref.read(vaultHostProvider.future);
    await open(await host.createBuiltIn(name, mockNotes: mockNotes, look: look));
  }

  /// Shows the folder picker and opens the folder (a folder already on the list is switched
  /// to, not added twice). False when the user cancels.
  Future<bool> addFolder() async {
    final host = await ref.read(vaultHostProvider.future);
    final picked = await host.pickFolder();
    if (picked == null) return false;
    final list = await ref.read(vaultRegistryProvider.future);
    final known = list.vaults
        .where((v) => v.kind == VaultKind.folder && v.path != null && v.path == picked.path)
        .firstOrNull;
    await (known == null ? _openAdded(picked) : open(known));
    return true;
  }

  /// Takes [record] off the list. Its files stay where they are, or go first ([deleteFiles]; when they
  /// can't, it stays on the list); its index cache goes. The open vault can't be forgotten (switch
  /// first). One with the lock on asks for Face ID or the passcode first: added again it would have no
  /// lock. False when that was refused.
  Future<bool> forget(VaultRecord record, {bool deleteFiles = false}) async {
    final locked = (await ref.read(devicePreferencesProvider.future)).vaultLock(record.id).isEnabled;
    if (locked && !await ref.read(deviceAuthProvider).authenticate('Remove a locked vault')) return false;
    await _forget(record, deleteFiles: deleteFiles);
    return true;
  }

  Future<void> _forget(VaultRecord record, {required bool deleteFiles}) => _serial(() async {
    if (record.id == _session?.record.id) return;
    if (deleteFiles) {
      final list = await ref.read(vaultRegistryProvider.future);
      final others = [
        for (final v in list.vaults)
          if (v.id != record.id) v,
      ];
      await (await ref.read(vaultHostProvider.future)).deleteFiles(record, others: others);
    }
    await ref.read(vaultRegistryProvider.notifier).remove(record.id);
    await (await ref.read(vaultHostProvider.future)).forget(record);
    await ref.read(devicePreferencesProvider.notifier).change((p) => p.withVaultLock(record.id, null));
    // The vault that failed to open at launch is gone: back to the first-launch choice
    // when nothing else is open.
    if (_session == null && state.hasError) state = const AsyncData(null);
  });

  Future<void> _serial(Future<void> Function() body) {
    final result = _tail.then((_) => body());
    _tail = result.then((_) {}, onError: (Object _) {});
    return result;
  }
}

/// The open vault's indexing progress (idle when nothing is open).
final indexProgressProvider = StreamProvider<IndexProgress>((ref) {
  final session = ref.watch(openVaultProvider).value;
  return session == null ? Stream.value(IndexProgress.idle) : session.indexer.progress;
});

/// What the open vault's index holds: its notes and its other files (Settings' "Contents").
typedef VaultContents = ({int notes, int files});

/// How many notes and other files the open vault's index holds, updated as it changes. The
/// subscription to the index's changes is cancelled when the vault changes (a paused one would
/// hold up the old index's close).
final vaultContentsProvider = StreamProvider<VaultContents>((ref) {
  final session = ref.watch(openVaultProvider).value;
  if (session == null) return Stream.value((notes: 0, files: 0));
  final counts = StreamController<VaultContents>();
  Future<void> count() async {
    try {
      final paths = await session.index.allIndexedPaths();
      final notes = paths.where((p) => p.kind == VaultItemKind.note).length;
      if (!counts.isClosed) counts.add((notes: notes, files: paths.length - notes));
    } on StateError {
      // The index closed meanwhile.
    }
  }

  unawaited(count());
  final changes = session.index.changes.listen((_) => unawaited(count()));
  ref.onDispose(() {
    unawaited(changes.cancel());
    unawaited(counts.close());
  });
  return counts.stream;
});

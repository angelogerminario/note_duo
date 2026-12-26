import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:git_crypt/git_crypt.dart' show VaultKeyRecord;
import 'package:sync/sync.dart';
import 'package:vault/vault.dart';

import '../open_vault.dart';

/// Git for the app: working copies in worker isolates (the UI isolate never does git).
/// Tests may override it with the inline `GitDartEngine`.
final gitEngineProvider = Provider<GitEngine>((ref) => const IsolateGitEngine());

/// What the sync UI uses of a git vault's sync: the [SyncController] in the app, a fake in
/// widget tests (the controller is a final class over a working copy).
abstract interface class VaultSync {
  SyncState get state;

  /// A new state after every change.
  Stream<SyncState> get states;
  Future<void> syncNow();
  void dismissNotice(int id);
  void dismissAllNotices();
  Future<void> mergeRewrittenRemote();
  Future<void> resetToRemote();
  Future<void> updateSettings(GitVaultSettings next);

  /// A file's text, the open note's when it's open; null when it isn't text.
  Future<String?> textAt(String path);

  /// Writes the resolved note ([text] null: as it is) and moves the copy to the trash.
  Future<void> resolve(ConflictItem conflict, {String? text});

  /// Replaces the note with its conflict copy (files that aren't text).
  Future<void> resolveTakingCopy(ConflictItem conflict);

  /// A file's versions in the history, newest first.
  Future<List<FileVersion>> versions(String path);

  /// A version's bytes.
  Future<Uint8List> content(FileVersion version);

  /// Puts [version] back at [path] (as a new change; the history keeps everything).
  Future<void> restoreVersion(FileVersion version, String path);

  /// Files deleted from the vault that the history still has, the latest first.
  Future<List<DeletedFile>> deletedFiles();

  /// Writes [file] back: at its path, or "Name (restored)" when something is there. Where.
  Future<String> restoreDeleted(DeletedFile file);

  /// The key this vault is encrypted with, when it is on this device.
  Future<VaultKeyRecord?> encryptionKey();

  /// Opens an encrypted vault with a key the user entered; [WrongVaultKey] when it doesn't.
  Future<void> unlock(VaultKeyRecord record);

  /// Encrypts what is uploaded from now on with [record]'s key (ENCRYPTION.md "Git vaults").
  Future<void> turnOnEncryption(VaultKeyRecord record, {required EncryptionHistory history});

  /// Uploads files readable again from the next commit on.
  Future<void> turnOffEncryption();

  /// The vault's rules changed and would leave notes readable ([SyncEncryptionLost]): the old ones back.
  Future<void> keepEncryption();

  /// The new rules are meant.
  Future<void> allowUnencrypted();

  /// Whether `.gitattributes` encrypts PDFs (a vault encrypted before they were left out).
  Future<bool> encryptsPdfs();

  /// Uploads PDFs unencrypted from the next commit on (docs/formats/PDF.md).
  Future<void> stopEncryptingPdfs();

  /// Only the latest history was downloaded (a clone without full history).
  Future<bool> isShallow();

  /// The app came to the foreground (or left it): checks run only while active.
  void setActive(bool active);

  /// The app is going to the background: commit and push what's there.
  Future<void> syncBeforeBackground();
}

final class _ControllerSync implements VaultSync {
  const _ControllerSync(this._c);
  final SyncController _c;

  @override
  SyncState get state => _c.state;
  @override
  Stream<SyncState> get states => _c.states;
  @override
  Future<void> syncNow() => _c.syncNow();
  @override
  void dismissNotice(int id) => _c.dismissNotice(id);
  @override
  void dismissAllNotices() => _c.dismissAllNotices();
  @override
  Future<void> mergeRewrittenRemote() => _c.mergeRewrittenRemote();
  @override
  Future<void> resetToRemote() => _c.resetToRemote();
  @override
  Future<void> updateSettings(GitVaultSettings next) => _c.updateSettings(next);
  @override
  Future<String?> textAt(String path) => _c.textAt(path);
  @override
  Future<void> resolve(ConflictItem conflict, {String? text}) => _c.resolve(conflict, text: text);
  @override
  Future<void> resolveTakingCopy(ConflictItem conflict) => _c.resolveTakingCopy(conflict);
  @override
  Future<List<FileVersion>> versions(String path) => _c.versions(VaultPath(path));
  @override
  Future<Uint8List> content(FileVersion version) => _c.content(version);
  @override
  Future<void> restoreVersion(FileVersion version, String path) =>
      _c.restoreVersion(version, VaultPath(path));
  @override
  Future<List<DeletedFile>> deletedFiles() => _c.deletedFiles();
  @override
  Future<String> restoreDeleted(DeletedFile file) async => (await _c.restoreDeleted(file)).value;
  @override
  Future<VaultKeyRecord?> encryptionKey() => _c.encryptionKeyRecord();
  @override
  Future<void> unlock(VaultKeyRecord record) => _c.unlock(record);
  @override
  Future<void> turnOnEncryption(VaultKeyRecord record, {required EncryptionHistory history}) =>
      _c.turnOnEncryption(record, history: history);
  @override
  Future<void> turnOffEncryption() => _c.turnOffEncryption();
  @override
  Future<void> keepEncryption() => _c.keepEncryption();
  @override
  Future<void> allowUnencrypted() => _c.allowUnencrypted();
  @override
  Future<bool> encryptsPdfs() => _c.encryptsPdfs();
  @override
  Future<void> stopEncryptingPdfs() => _c.stopEncryptingPdfs();
  @override
  Future<bool> isShallow() => _c.repository.isShallow();
  @override
  void setActive(bool active) => _c.setActive(active);
  @override
  Future<void> syncBeforeBackground() => _c.syncBeforeBackground();
}

/// The open vault's sync; null when it isn't a git vault.
final vaultSyncProvider = Provider<VaultSync?>((ref) {
  final controller = ref.watch(openVaultProvider.select((s) => s.value?.sync));
  return controller == null ? null : _ControllerSync(controller);
});

/// The open vault's sync state as it changes; null when it isn't a git vault.
final syncStateProvider = StreamProvider<SyncState?>((ref) async* {
  final sync = ref.watch(vaultSyncProvider);
  if (sync == null) {
    yield null;
    return;
  }
  yield sync.state;
  yield* sync.states;
});

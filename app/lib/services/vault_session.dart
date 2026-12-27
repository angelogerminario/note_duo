import 'dart:async';

import 'package:sync/sync.dart' show GitProgressCallback, GitVaultRequest, RemoteRefs, SyncController;
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

import '../platform/file_dialogs.dart';
import '../platform/folder_access.dart';
import 'local_encryption.dart';
import 'open_documents.dart';
import 'vault_record.dart';

/// An open vault: its files, its index (in a worker isolate in the app) and the indexer that keeps
/// the index in step with the files. One is open at a time; switching opens the next one before
/// closing this one.
final class VaultSession {
  VaultSession({
    required this.record,
    required this.root,
    required this.vault,
    required this.config,
    required this.index,
    required this.indexer,
    OpenDocuments? documents,
    this.sync,
    this.encryption,
    this.indexPath,
    Future<void> Function()? onClose,
  }) : documents = documents ?? OpenDocuments(),
       _onClose = onClose;

  /// The record as opened (a stale bookmark comes back refreshed).
  final VaultRecord record;

  /// The vault folder (absolute).
  final String root;

  /// The index's database file (its -wal and -shm beside it); null when it isn't a file.
  final String? indexPath;
  final Vault vault;
  final VaultConfig config;
  final IndexRunner index;
  final VaultIndexer indexer;

  /// A git vault's sync (started by the host; stopped first when the vault closes: it saves
  /// the open notes and commits what's left).
  final SyncController? sync;

  /// A local vault's encryption (null for a git vault: its sync encrypts in the repository).
  final LocalEncryption? encryption;
  final Future<void> Function()? _onClose;
  Future<void>? _closing;

  /// A picked folder that may not be changed (`folder_guard.dart`) opens through
  /// `ReadOnlyFileSystem`.
  bool get readOnly => record.isReadOnly;

  bool get isClosed => _closing != null;

  /// The notes and canvases open in it: saved when it closes, and the git sync's workspace.
  final OpenDocuments documents;
  final _pending = <Future<void>>{};

  /// Adds an open note or canvas; the function returned takes it out.
  void Function() addDocument(OpenDocument document) => documents.add(document);

  /// Saves every open note and canvas now.
  Future<void> saveAll() => documents.saveAll();

  /// The vault stays open until [work] (a closed note's last save) is done.
  void keepOpenFor(Future<void> work) {
    final tracked = work.catchError((Object _) {});
    _pending.add(tracked);
    unawaited(tracked.whenComplete(() => _pending.remove(tracked)));
  }

  /// Stops following changes, closes the vault and the index, then releases the folder.
  /// Calling it again returns the same future.
  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    // Open notes save first, and notes closed just before finish saving; then the sync
    // commits them.
    await Future.wait([saveAll(), ..._pending]);
    await sync?.stop().catchError((Object _) {});
    // The watcher's timers stop now, whatever the awaits below take.
    vault.stopWatching();
    await indexer.stop();
    await vault.close();
    encryption?.dispose();
    await index.close();
    await _onClose?.call();
  }
}

/// Where vaults live on this device: makes, picks, opens and forgets them.
abstract interface class VaultHost {
  /// Resolves [record]'s folder, reads its config (bootstrapped; a read-only folder's
  /// is only read), opens its index and starts the indexer.
  Future<VaultSession> open(VaultRecord record);

  /// A new, empty built-in vault folder named after [name] (made unique), filled with
  /// the test vault's files when [mockNotes] (the developer option), [look] kept as its look. Not opened.
  Future<VaultRecord> createBuiltIn(String name, {bool mockNotes = false, Map<String, Object?>? look});

  /// Answers [VaultEncryptionChanged] for [record]: [keep] the encryption this device remembers, or take
  /// what the folder says.
  Future<void> settleEncryption(VaultRecord record, {required bool keep});

  bool get canPickFolder;

  /// The folder picker; null when cancelled. Not opened.
  Future<VaultRecord?> pickFolder();

  /// The one of [vaults] whose folder was [picked] again, with the new bookmark; null when none has it.
  Future<VaultRecord?> pickedAgain(VaultRecord picked, Iterable<VaultRecord> vaults);

  /// Deletes what the app keeps for [record] outside the vault (its index cache). The vault's
  /// files are never touched.
  Future<void> forget(VaultRecord record);

  /// Deletes [record]'s folder and all in it, for good. Refused ([VaultUnavailable]) when the folder
  /// is read-only, or holds more than the vault: one of [others], the app's own folder, the user's
  /// home. One already gone is fine.
  Future<void> deleteFiles(VaultRecord record, {required List<VaultRecord> others});

  /// Deletes the index caches of vaults whose id isn't in [keep].
  Future<void> removeStaleCaches(Iterable<String> keep);

  /// A repository's branches: checks the address and the token in one small request.
  Future<RemoteRefs> gitBranches(GitVaultRequest request);

  /// Clones [request]'s repository into a new git vault folder named after it (made unique).
  /// Not opened. A failure leaves no folder behind.
  Future<VaultRecord> cloneGit(GitVaultRequest request, {GitProgressCallback? progress});

  /// Connects [record]'s vault to [request]'s repository (the first sync merges both sides).
  /// A vault in the app's folder becomes a git vault in place (same id); a picked folder,
  /// where git would damage a synced folder's files, is copied into a new git vault first
  /// (the original stays as it is). The remote is downloaded here ([progress]): an
  /// encrypted one's attributes go into the vault before anything is committed. An encrypted
  /// local vault is decrypted, through [vault] when it is open, and keeps its key in git. Not opened.
  Future<VaultRecord> connectGit(
    VaultRecord record,
    GitVaultRequest request, {
    Vault? vault,
    GitProgressCallback? progress,
  });

  /// Removes git from [record]'s git vault (closed first): the notes stay, the repository
  /// isn't touched. The same vault as a built-in one.
  Future<VaultRecord> disconnectGit(VaultRecord record);
}

/// The vault can't be opened: its folder is gone or can't be reached.
final class VaultUnavailable implements Exception {
  const VaultUnavailable(this.message);

  final String message;

  @override
  String toString() => 'VaultUnavailable($message)';
}

/// Why opening a vault failed, in words for the user.
String describeVaultError(Object error) => switch (error) {
  VaultUnavailable(:final message) ||
  FolderUnavailable(:final message) ||
  FileDialogUnavailable(:final message) => message,
  VaultNewerFormat() => 'This vault was made by a newer version of Note Duo. Update the app to open it.',
  VaultAccessDenied() => "Note Duo isn't allowed to read this folder.",
  VaultInvalidName(:final name) => fileNameProblem(name) ?? 'That name can’t be used.',
  VaultIoError(:final message) => message,
  VaultEncryptionChanged() => 'This vault’s encryption was changed outside this device.',
  VaultLocked() => 'This vault is encrypted, and its key isn’t on this device.',
  _ => '$error',
};

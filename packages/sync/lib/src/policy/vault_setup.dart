// Making a git vault: cloning a repository into a new vault folder, or connecting a vault folder to
// a repository (empty or not). Picking the folder, iCloud copies and encrypted local vaults are the
// app's.
import 'dart:io';

import 'package:git_crypt/git_crypt.dart';
import 'package:vault/vault.dart';

import '../git/git_backend.dart';
import '../git/git_crypt_filter.dart';
import '../git/git_errors.dart';
import '../git/git_types.dart';
import 'git_crypt_file_cipher.dart';
import 'sync_settings.dart';

/// What the clone/connect form collected.
final class GitVaultRequest {
  const GitVaultRequest({
    required this.url,
    this.branch,
    this.accountId,
    this.credentials,
    required this.authorName,
    required this.authorEmail,
    required this.deviceName,
    this.depth,
    this.syncOnCellular = true,
    this.encryptWith,
  });

  /// The repository (`GitRemoteAddress.url` for what people type).
  final String url;

  /// Null: the remote's default branch.
  final String? branch;
  final String? accountId;
  final GitCredentials? credentials;
  final String authorName, authorEmail, deviceName;

  /// Download only the latest [depth] commits (null: everything).
  final int? depth;
  final bool syncOnCellular;

  /// A new, empty repository encrypted from its first commit (the app's New Repository): the
  /// fingerprint of a key in the setup's key store. git-crypt's attributes go into the vault
  /// before anything is committed, so no note reaches the repository readable.
  final String? encryptWith;

  GitVaultSettings settings(String branch, {String? encryptionKey}) => GitVaultSettings(
        remoteUrl: url,
        branch: branch,
        accountId: accountId,
        authorName: authorName,
        authorEmail: authorEmail,
        deviceName: deviceName,
        syncOnCellular: syncOnCellular,
        encryptionKey: encryptionKey,
      );
}

abstract final class GitVaultSetup {
  /// The remote's branches (checks the address and token in one small request).
  static Future<RemoteRefs> branches(GitEngine engine, GitVaultRequest request) =>
      engine.listRemote(request.url, credentials: request.credentials);

  /// Clones into [folder] (missing or empty) and saves the sync settings. An encrypted
  /// repository is unlocked with a matching key from [keys] when there is one; otherwise it
  /// stays downloaded but without files (`needsCloneCheckout`) and the sync screens ask for
  /// the key. Any failure leaves no folder behind, if it didn't exist before.
  static Future<GitVaultSettings> clone(
    GitEngine engine,
    String folder,
    GitVaultRequest request, {
    VaultKeyStore? keys,
    GitProgressCallback? progress,
  }) async {
    final existed = Directory(folder).existsSync();
    GitBackend? repo;
    try {
      String? encryptionKey;
      try {
        repo = await engine.clone(folder,
            url: request.url,
            branch: request.branch,
            credentials: request.credentials,
            depth: request.depth,
            progress: progress);
      } on GitFilterUnavailable {
        repo = await engine.open(folder);
        final record = await keys?.decrypting(await repo.storedSamples(limit: 5));
        if (record != null) {
          await repo.setFilter(GitCryptFilter(record.key));
          await repo.finishClone(progress: progress);
          encryptionKey = record.fingerprint;
        }
      }
      encryptionKey ??= await _startEncrypted(folder, request.encryptWith, keys);
      final settings = request.settings(await repo.branch(), encryptionKey: encryptionKey);
      await settings.save(folder);
      return settings;
    } on Object {
      await repo?.close();
      repo = null;
      if (!existed && Directory(folder).existsSync()) await Directory(folder).delete(recursive: true);
      rethrow;
    } finally {
      await repo?.close();
    }
  }

  /// Turns the vault in [folder] into a git vault connected to the request's repository. The
  /// first sync merges both sides: an empty remote just receives the notes, one with notes is
  /// merged file by file (nothing is overwritten).
  ///
  /// An encrypted local vault stays encrypted: its files are decrypted here (a git vault is plain
  /// on the device) and git-crypt is set up with the same key, so nothing reaches the repository
  /// readable; [vault] is the open vault for [folder], if any. [VaultKeyMissing] when its key isn't
  /// in [keys].
  ///
  /// The remote is fetched here: when it is encrypted, its git-crypt attributes are written
  /// into the vault before anything is committed, so the vault's notes are encrypted too (or
  /// the sync waits, locked, for the key). Without this the first sync committed them before
  /// it knew, and they reached the repository readable. A matching key from [keys] is
  /// remembered in the settings.
  static Future<GitVaultSettings> connect(
    GitEngine engine,
    String folder,
    GitVaultRequest request, {
    VaultKeyStore? keys,
    Vault? vault,
    GitProgressCallback? progress,
  }) async {
    final refs = await branches(engine, request);
    final branch = request.branch ?? refs.defaultBranch ?? 'main';
    // Asked before anything is changed: is its key here?
    await _localKey(folder, keys);
    final repo = engine.exists(folder)
        ? await engine.open(folder)
        : await engine.create(folder, branch: branch);
    try {
      await repo.setRemote(request.url, branch: branch);
      String? remote;
      if (refs.refs.containsKey('refs/heads/$branch') &&
          await repo.fetch(credentials: request.credentials, progress: progress) != null) {
        remote = await repo.committedAttributes();
      }
      // The files are decrypted last: a network that fails before leaves the vault as it was.
      final carried =
          await _carryOverEncryption(folder, vault, keys) ?? await _startEncrypted(folder, request.encryptWith, keys);
      var settings = request.settings(branch, encryptionKey: carried);
      if (remote != null && GitCryptFilter.mentionsGitCrypt(remote)) {
        _carryAttributes(folder, remote);
        final record = carried == null ? await keys?.decrypting(await repo.storedSamples(limit: 5)) : null;
        settings = request.settings(branch, encryptionKey: carried ?? record?.fingerprint);
      }
      await settings.save(folder);
      return settings;
    } finally {
      await repo.close();
    }
  }

  /// The mark of an encrypted local vault and its key; null for a plain one.
  static Future<({VaultEncryptionMarker marker, VaultKeyRecord record})?> _localKey(
      String folder, VaultKeyStore? keys) async {
    final marker = await Vault.encryptionMarker(IoFileSystem(folder));
    if (marker == null) return null;
    final record = await keys?.byFingerprint(marker.keyFingerprint);
    return record == null ? throw const VaultKeyMissing() : (marker: marker, record: record);
  }

  /// Decrypts an encrypted local vault in place and adds git-crypt's attributes; the key's
  /// fingerprint, or null for a plain vault.
  static Future<String?> _carryOverEncryption(String folder, Vault? vault, VaultKeyStore? keys) async {
    final found = await _localKey(folder, keys);
    if (found == null) return null;
    final (:marker, :record) = found;
    final target = vault ?? Vault(IoFileSystem(folder));
    try {
      return await _decrypt(folder, target, marker, record);
    } on Object {
      await _encryptAgain(target, marker, record);
      rethrow;
    } finally {
      if (vault == null) await target.close();
    }
  }

  static Future<String> _decrypt(
      String folder, Vault target, VaultEncryptionMarker marker, VaultKeyRecord record) async {
    await target.writeEncryptionMarker(marker.turningOff());
    await target.setCipher(GitCryptFileCipher(record.key, encryptsWrites: false));
    await target.convertAllFiles(encrypt: false, cipher: GitCryptFileCipher(record.key));
    final file = File('$folder/.gitattributes');
    file.writeAsStringSync(GitCryptFilter.attributesAdding(file.existsSync() ? file.readAsStringSync() : null));
    await target.writeEncryptionMarker(null);
    await target.setCipher(null);
    return record.fingerprint;
  }

  /// The vault didn't become a git vault: its files are encrypted again, as they were. The mark goes
  /// first, so what can't be written now is encrypted the next time the vault opens.
  static Future<void> _encryptAgain(Vault target, VaultEncryptionMarker marker, VaultKeyRecord record) async {
    try {
      await target.writeEncryptionMarker(marker);
      await target.setCipher(GitCryptFileCipher(record.key));
      await target.convertAllFiles(encrypt: true, cipher: GitCryptFileCipher(record.key));
    } on Object {
      // The first error is the one to tell.
    }
  }

  /// git-crypt's attributes for a vault encrypted from its first commit with the key
  /// [fingerprint] (in [keys], else [VaultKeyMissing]); the fingerprint, or null when none is
  /// asked for.
  static Future<String?> _startEncrypted(String folder, String? fingerprint, VaultKeyStore? keys) async {
    if (fingerprint == null) return null;
    if (await keys?.byFingerprint(fingerprint) == null) throw const VaultKeyMissing();
    final file = File('$folder/.gitattributes');
    file.writeAsStringSync(GitCryptFilter.attributesAdding(file.existsSync() ? file.readAsStringSync() : null));
    return fingerprint;
  }

  /// The remote's attributes as they are when the vault has none (so the first merge sees
  /// the same file on both sides), else the vault's own with the git-crypt lines added.
  static void _carryAttributes(String folder, String remote) {
    final file = File('$folder/.gitattributes');
    final local = file.existsSync() ? file.readAsStringSync() : null;
    if (GitCryptFilter.mentionsGitCrypt(local)) return;
    file.writeAsStringSync(local == null ? remote : GitCryptFilter.attributesAdding(local));
  }
}

/// The vault is encrypted with a key this device doesn't have.
final class VaultKeyMissing implements Exception {
  const VaultKeyMissing();

  @override
  String toString() => "This vault's encryption key isn't on this device.";
}

part of 'sync_controller.dart';

// Encrypted git vaults (git-crypt format; ENCRYPTION.md "Git vaults"): notes are plain in the
// folder, encrypted in the repository. `.gitattributes` decides (filter=git-crypt); the key
// is found by fingerprint, or by trying the stored keys on an encrypted blob. Without the key
// nothing is committed, downloaded or checked out (SyncEncryptionLocked).

/// What turning encryption on does to the history.
enum EncryptionHistory {
  /// Encrypt from the next commit on; older commits stay readable on the host.
  keepHistory,

  /// Replace the history with one encrypted commit (force push). Other devices re-download.
  startFresh,
}

/// The key doesn't decrypt this vault's files.
final class WrongVaultKey implements Exception {
  const WrongVaultKey();
  @override
  String toString() => 'WrongVaultKey';
}

/// Nothing in the vault is encrypted yet: a wrong key couldn't be told from the right one.
final class VaultKeyUntested implements Exception {
  const VaultKeyUntested();
  @override
  String toString() => 'VaultKeyUntested';
}

extension SyncEncryption on SyncController {
  File get _attributesFile => File(p.join(folder, '.gitattributes'));

  /// Read through the vault (writes go to the file: the vault refuses new dot-names).
  Future<String?> _worktreeAttributes() async {
    try {
      return await vault.readText(VaultPath('.gitattributes'));
    } on VaultException {
      return null;
    }
  }

  /// Every `.gitattributes` in the vault: git reads one in any folder.
  Future<List<File>> _attributesFiles() async {
    final found = <File>[];
    final pending = [Directory(folder)];
    while (pending.isNotEmpty) {
      await for (final entity in pending.removeLast().list(followLinks: false)) {
        final name = p.basename(entity.path);
        if (entity is Directory && name != '.git') pending.add(entity);
        if (entity is File && name == '.gitattributes') found.add(entity);
      }
    }
    return found;
  }

  /// When sync starts: installs the key, or stops sync until the user unlocks.
  Future<void> _prepareEncryption() async {
    String? committed;
    try {
      committed = await repository.committedAttributes();
    } on Object {
      committed = null;
    }
    final worktree = await _worktreeAttributes();
    final needsKey = GitCryptFilter.mentionsGitCrypt(worktree) || GitCryptFilter.mentionsGitCrypt(committed);
    _encrypted = GitCryptFilter.mentionsGitCrypt(worktree ?? committed);
    // A key is also wanted for old encrypted versions after encryption was turned off.
    final record = await _findKey();
    if (record != null) {
      await _install(record);
      // A clone that stopped for the key: the files can be written now.
      if (await repository.needsCloneCheckout()) {
        await repository.finishClone();
        vault.hint();
        _encrypted = GitCryptFilter.mentionsGitCrypt(await _worktreeAttributes());
      }
    } else if (needsKey) {
      _problem = const SyncEncryptionLocked();
    }
    if (_encrypted) await workspace.protectFiles(true);
    _changed();
  }

  Future<VaultKeyRecord?> _findKey() async {
    final fingerprint = _settings.encryptionKey;
    if (fingerprint != null) {
      final record = await keys.byFingerprint(fingerprint);
      if (record != null) return record;
    }
    try {
      return await keys.decrypting(await repository.storedSamples(limit: 5));
    } on GitException {
      return null;
    }
  }

  Future<void> _install(VaultKeyRecord record) async {
    await repository.setFilter(GitCryptFilter(record.key));
    if (_settings.encryptionKey != record.fingerprint) {
      _settings = _settings.copyWith(encryptionKey: record.fingerprint);
      _changed();
      await _settings.save(folder);
    }
  }

  /// The key record in use, when there is one on this device.
  Future<VaultKeyRecord?> encryptionKeyRecord() async {
    final fingerprint = _settings.encryptionKey;
    return fingerprint == null ? null : keys.byFingerprint(fingerprint);
  }

  /// Unlocks an encrypted vault with a key the user entered (a phrase or a key file). The
  /// key is saved only when it opens this vault's files; [WrongVaultKey] otherwise.
  Future<void> unlock(VaultKeyRecord record) async {
    await _exclusive(() async {
      final samples = await repository.storedSamples(limit: 5);
      final sample = samples.where(GitCrypt.isEncrypted).firstOrNull;
      if (sample == null) throw const VaultKeyUntested();
      if (!GitCrypt.canDecrypt(sample, record.key)) throw const WrongVaultKey();
      await keys.save(record);
      await _install(record);
      if (_problem is SyncEncryptionLocked) _problem = null;
      if (await repository.needsCloneCheckout()) {
        await repository.finishClone();
        vault.hint();
      }
      _encrypted = GitCryptFilter.mentionsGitCrypt(await _worktreeAttributes());
      await workspace.protectFiles(_encrypted);
      await _refreshLocalState();
    });
    unawaited(_request(SyncReason.manual));
  }

  /// Encrypts the vault from now on with [record]'s key: writes `.gitattributes`, commits
  /// every file encrypted and uploads. [EncryptionHistory.startFresh] replaces the history
  /// (force push; the old one stays under `refs/noteduo/before-encryption-…`).
  Future<void> turnOnEncryption(VaultKeyRecord record, {required EncryptionHistory history}) async {
    await workspace.saveAll();
    await keys.save(record);
    final credentials = history == EncryptionHistory.startFresh ? await _credentials() : null;
    await _exclusive(() async {
      await _install(record);
      await _attributesFile.writeAsString(GitCryptFilter.attributesAdding(await _worktreeAttributes()), flush: true);
      _encrypted = true;
      final message = SyncMessages.encryptionOn(_settings.deviceName);
      switch (history) {
        case EncryptionHistory.keepHistory:
          await repository.commitWorkTree(message, _settings.author);
        case EncryptionHistory.startFresh:
          final stamp = clock.now().toUtc().toIso8601String().split('.').first.replaceAll(':', '-');
          await repository.commitWorkTreeAsNewRoot(message, _settings.author, backupName: 'before-encryption-$stamp');
          _setPhase(SyncPhase.uploading);
          try {
            await _upload(credentials, force: true);
          } finally {
            _setPhase(SyncPhase.idle);
          }
      }
      await workspace.protectFiles(true);
      await _refreshLocalState();
    });
    unawaited(_request(SyncReason.manual));
  }

  /// Stores every file readable again: the git-crypt rules go, in every folder and whoever wrote
  /// them, and one commit holds all the files as they are here. The history stays encrypted; the
  /// key is kept so old versions still open.
  Future<void> turnOffEncryption() async {
    await workspace.saveAll();
    await _exclusive(() async {
      for (final file in await _attributesFiles()) {
        final text = await file.readAsString();
        if (!GitCryptFilter.mentionsGitCrypt(text)) continue;
        final remaining = GitCryptFilter.attributesRemovingFrom(text);
        await (remaining == null ? file.delete() : file.writeAsString(remaining, flush: true));
      }
      await repository.acceptEncryptionRules();
      _encrypted = false;
      await repository.commitWorkTree(SyncMessages.encryptionOff(_settings.deviceName), _settings.author);
      await workspace.protectFiles(false);
      await _refreshLocalState();
    });
    unawaited(_request(SyncReason.manual));
  }

  /// The rules that came would store notes readable ([SyncEncryptionLost]): back to those before.
  Future<void> keepEncryption() => _decideEncryption(repository.restoreEncryptionRules);

  /// The rules that came are meant: what they leave out is stored readable from now on.
  Future<void> allowUnencrypted() => _decideEncryption(repository.acceptEncryptionRules);

  Future<void> _decideEncryption(Future<void> Function() decide) async {
    await _exclusive(() async {
      await decide();
      if (_problem is SyncEncryptionLost) _problem = null;
      _encrypted = GitCryptFilter.mentionsGitCrypt(await _worktreeAttributes());
      await workspace.protectFiles(_encrypted);
      await _refreshLocalState();
    });
    await _request(SyncReason.manual);
  }

  /// Whether the vault's `.gitattributes` encrypts PDFs (a vault encrypted before Note Duo
  /// left them out, docs/formats/PDF.md).
  Future<bool> encryptsPdfs() async => GitCryptFilter.encryptsPdfs(await _worktreeAttributes());

  /// Stores PDFs unencrypted from the next commit on, so writing on one adds only the ink to
  /// the repository (docs/formats/PDF.md): the attributes' PDF lines added and committed.
  Future<void> stopEncryptingPdfs() async {
    await workspace.saveAll();
    await _exclusive(() async {
      final attributes = await _worktreeAttributes();
      if (!GitCryptFilter.encryptsPdfs(attributes)) return;
      await _attributesFile.writeAsString(GitCryptFilter.attributesKeepingPdfsPlain(attributes!), flush: true);
      await repository.acceptEncryptionRules();
      await repository.commitWorkTree(SyncMessages.pdfsUnencrypted(_settings.deviceName), _settings.author);
      await _refreshLocalState();
    });
    unawaited(_request(SyncReason.manual));
  }
}

part of 'sync_controller.dart';

// What the user can do with a git vault besides syncing: version history, recovering
// deleted files, resolving conflicts, resetting to the remote, disconnecting.

extension SyncActions on SyncController {
  // History.

  Future<List<FileVersion>> versions(VaultPath path) => repository.versions(path.value);

  Future<Uint8List> content(FileVersion version) => repository.blob(version.blob);

  /// Puts an old version back (as a new change; history keeps everything).
  Future<void> restoreVersion(FileVersion version, VaultPath to) async => _writeBack(await content(version), to);

  Future<List<DeletedFile>> deletedFiles() => repository.deletedFiles();

  /// Writes a deleted file back; "Name (restored).md" when something is at its path now.
  Future<VaultPath> restoreDeleted(DeletedFile deleted) async {
    var path = VaultPath(deleted.path);
    if (await vault.exists(path)) {
      final (stem, ext) = splitExtension(path.value);
      path = VaultPath('$stem (restored)$ext');
    }
    await _writeBack(await repository.blob(deleted.blob), path);
    return path;
  }

  /// Open documents take text through the app (and save); anything else goes to the file.
  Future<void> _writeBack(Uint8List data, VaultPath path) async {
    String? text;
    try {
      text = utf8.decode(data);
    } on FormatException {
      text = null;
    }
    if (text == null || !await workspace.replaceOpenText(path, text)) await vault.write(path, data);
    noteLocalChange();
  }

  // Conflicts.

  /// A document's text, open or not (the conflict view's two sides).
  Future<String?> textAt(String path) async {
    final p = VaultPath.tryParse(path);
    if (p == null) return null;
    final open = workspace.openText(p);
    if (open != null) return open;
    try {
      return await vault.readText(p);
    } on VaultException {
      return null;
    }
  }

  /// Saves the resolved note ([text] null: keep it as it is) and moves the conflict copy to
  /// the vault's trash.
  Future<void> resolve(ConflictItem conflict, {String? text}) async {
    final note = VaultPath(conflict.notePath);
    if (text != null && !await workspace.replaceOpenText(note, text)) await vault.writeText(note, text);
    await vault.trash(VaultPath(conflict.copyPath));
    await _refreshConflicts();
    _changed();
    noteLocalChange();
  }

  /// Replaces the note with the conflict copy (files that aren't text).
  Future<void> resolveTakingCopy(ConflictItem conflict) async {
    final copy = VaultPath(conflict.copyPath);
    await _writeBack(await vault.readBytes(copy), VaultPath(conflict.notePath));
    await vault.trash(copy);
    await _refreshConflicts();
    _changed();
  }

  // Recovery.

  /// After the remote's history was rewritten: merge with it as it is now.
  Future<void> mergeRewrittenRemote() {
    _acceptsRewrittenRemote = true;
    _problem = null;
    return syncNow();
  }

  /// Makes this vault exactly what the remote has. Local changes are saved first: the last
  /// local commit stays reachable (`refs/noteduo/before-reset-…`) and the files that differ
  /// are copied to `.trash/Before reset <date>/`.
  Future<void> resetToRemote() async {
    final credentials = await _credentials();
    await workspace.saveAll();
    await _exclusive(() async {
      _setPhase(SyncPhase.checking);
      try {
        await _commitLocal();
        final remote = await repository.fetch(credentials: credentials);
        if (remote == null) return;
        final stamp = ConflictCopy.stamp(clock.now());
        final head = await repository.head();
        if (head != null && head != remote) {
          // Ref names can't hold spaces.
          await repository.saveBackupRef('before-reset-${stamp.replaceAll(' ', '-')}', head);
          for (final change in await repository.changes(head, remote)) {
            if (change.before != null) await _backUp(change.path, 'Before reset $stamp');
          }
        }
        await repository.hardReset(remote);
        vault.hint();
        _problem = null;
        _acceptsRewrittenRemote = false;
        _rewrittenFrom = null;
        await _refreshLocalState();
      } finally {
        _setPhase(SyncPhase.idle);
      }
    });
  }

  Future<void> _backUp(String path, String folder) async {
    try {
      final from = VaultPath(path);
      if (!await vault.exists(from)) return;
      await vault.write(VaultPath('.trash/$folder/$path'), await vault.readBytes(from));
    } on Object {
      // Best effort: the backup ref keeps the content anyway.
    }
  }

  /// Stops syncing and removes git from the vault folder. The notes stay.
  Future<void> disconnect() async {
    await stop();
    await Directory(p.join(folder, '.git')).delete(recursive: true);
  }
}

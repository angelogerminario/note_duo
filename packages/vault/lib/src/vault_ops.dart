part of 'vault.dart';

// Unique names, moving, `.noteduo/` metadata and bootstrap.

final _numbered = RegExp(r'^(.*\S) (\d{1,6})$');
final _random = Random();

extension VaultOps on Vault {
  /// A path nothing is at yet: `Untitled.md`, `Untitled 1.md`… (`Note 3.md` goes on as
  /// `Note 4.md`); folders too. New names are NFC.
  Future<VaultPath> uniquePath(VaultPath desired) => _serial(() => _unique(desired));

  Future<VaultPath> _unique(VaultPath desired) async {
    if (desired.isRoot || !await _exists(desired)) return desired;
    final ext = desired.extension;
    // Keep the extension as spelled (`.MD`).
    final spelledExt = ext.isEmpty ? '' : desired.name.substring(desired.name.length - ext.length);
    var base = desired.stem;
    var counter = 1;
    final m = _numbered.firstMatch(base);
    if (m != null) {
      base = m[1]!;
      counter = int.parse(m[2]!) + 1;
    }
    final folder = desired.parent ?? VaultPath.root;
    while (true) {
      final candidate = folder.child(nfc('$base $counter${spelledExt.isEmpty ? '' : '.$spelledExt'}'));
      if (candidate != null && !await _exists(candidate)) return candidate;
      counter++;
    }
  }

  /// Moves or renames a file or folder (links are rewritten elsewhere, from the index's
  /// rename plan). Case-only renames work on case-insensitive volumes.
  Future<void> move(VaultPath from, VaultPath to) => _serial(() async {
    if (from.value == to.value) return;
    if (from.isRoot || to.isRoot) throw const VaultInvalidName('');
    if (!await _exists(from)) throw VaultNotFound(from);
    if (to.isWithin(from)) throw VaultIoError("Can't move $from into itself");
    final caseOnly = from.key.toLowerCase() == to.key.toLowerCase();
    if (!caseOnly && await _exists(to)) throw VaultAlreadyExists(to);
    if (from.name != to.name && fileNameProblem(to.name) != null) {
      throw VaultInvalidName(to.name);
    }
    final descendants = await _descendants(from);
    final newFolders = await _missingAncestors(to);
    await _rawMove(from, to, caseOnly: caseOnly);
    for (final folder in newFolders) {
      await _recordOwn(VaultCreated(folder), added: [folder]);
    }
    await _recordOwn(VaultMoved(from, to), removed: from, added: [to]);
    for (final child in descendants) {
      final target = to.child(child.value.substring(from.value.length + 1));
      if (target != null) await _recordOwn(VaultMoved(child, target));
    }
  });

  /// Visible items inside a folder (none for a file).
  Future<List<VaultPath>> _descendants(VaultPath path) async {
    final s = await fs.stat(path.value);
    if (s == null || !s.isFolder) return [];
    return [...(await scanVisible(fs, path)).keys]..sort();
  }

  /// A move without checks or events; creates the destination's parent.
  Future<void> _rawMove(VaultPath from, VaultPath to, {required bool caseOnly}) =>
      Vault._guard(from, () async {
        final parent = to.parent;
        if (parent != null && !parent.isRoot) await fs.createFolder(parent.value);
        if (caseOnly) {
          // A case-insensitive volume sees both names as one item: hop through a temporary
          // sibling.
          final hop =
              '${from.parent!.isRoot ? '' : '${from.parent!.value}/'}'
              '.noteduo-rename-${_random.nextInt(1 << 32).toRadixString(36)}';
          await fs.move(from.value, hop);
          // Still there: another file, on a disk that tells capitals apart (Linux).
          if (await fs.stat(to.value) != null) {
            await fs.move(hop, from.value);
            throw VaultAlreadyExists(to);
          }
          await fs.move(hop, to.value);
        } else {
          await fs.move(from.value, to.value);
        }
      });

  // Folders' looks (FILE_FORMATS.md, "Folder looks").

  /// The look of every customized folder, by folder; one that can't be read is left out.
  /// While the watcher runs, its snapshot says where they are; otherwise the vault is walked.
  Future<Map<VaultPath, FolderLook>> folderLooks() => _serial(() async {
    Iterable<VaultPath> files;
    if (_snapshot case final snap?) {
      files = snap.keys.where(FolderLook.isFile).toList();
    } else {
      try {
        files = (await scanVisible(fs, VaultPath.root, looks: true)).keys.where(FolderLook.isFile);
      } on FsException {
        return const <VaultPath, FolderLook>{};
      }
    }
    final out = <VaultPath, FolderLook>{};
    for (final file in files) {
      try {
        out[file.parent!] = FolderLook.decode(decodeText(await _read(file)));
      } on VaultException {
        // gone since, or unreadable: the plain folder
      }
    }
    return out;
  });

  /// Sets [folder]'s look; an empty one deletes the file.
  Future<void> setFolderLook(VaultPath folder, FolderLook look) => _serial(() async {
    if (folder.isRoot) throw const VaultInvalidName('');
    final s = await fs.stat(folder.value);
    if (s == null || !s.isFolder) throw VaultNotFound(folder);
    final path = FolderLook.fileOf(folder);
    if (look.isEmpty) {
      if (!await _exists(path)) return;
      await Vault._guard(path, () => fs.delete(path.value));
      await _recordOwn(VaultDeleted(path), removed: path);
      return;
    }
    await _write(path, encodeText(prettyJson(look.toJson())), mustNotExist: false, validate: false);
  });

  // `.noteduo/` metadata.

  static VaultPath _metadataPath(String name) {
    final p = name.isEmpty || name.contains('/') || name.startsWith('.')
        ? null
        : Vault.metadataFolder.child('$name.json');
    if (p == null) throw VaultInvalidName(name);
    return p;
  }

  /// `.noteduo/<name>.json` as JSON; null when absent.
  Future<Object?> readMetadata(String name) => _serial(() => _readMetadata(name));

  Future<Object?> _readMetadata(String name) async {
    final path = _metadataPath(name);
    if (!await _exists(path)) return null;
    final text = decodeText(await _read(path));
    try {
      return jsonDecode(text);
    } on FormatException catch (e) {
      throw VaultIoError("Couldn't read $path: ${e.message}");
    }
  }

  /// Writes `.noteduo/<name>.json` ([prettyJson]).
  Future<void> writeMetadata(String name, Object? json) => _serial(() => _writeMetadata(name, json));

  Future<void> _writeMetadata(String name, Object? json) =>
      _write(_metadataPath(name), encodeText(prettyJson(json)), mustNotExist: false, validate: false);

  /// Deletes `.noteduo/<name>.json` (nothing when it is absent).
  Future<void> deleteMetadata(String name) => _serial(() async {
    final path = _metadataPath(name);
    if (!await _exists(path)) return;
    await Vault._guard(path, () => fs.delete(path.value));
    await _recordOwn(VaultDeleted(path), removed: path);
  });

  /// The names of the files in `.noteduo/<folder>/` (the vault's fonts: `fonts`), sorted;
  /// none when it is absent.
  Future<List<String>> metadataFiles(String folder) => _serial(() async {
        final path = _metadataFolder(folder);
        if ((await fs.stat(path.value))?.isFolder != true) return const <String>[];
        final entries = await Vault._guard(path, () => fs.list(path.value));
        return [
          for (final e in entries)
            if (!e.stat.isFolder && !e.name.startsWith('.')) e.name,
        ]..sort();
      });

  /// How many bytes `.noteduo/<folder>/<name>` has; 0 when it is absent.
  Future<int> metadataFileSize(String folder, String name) =>
      _serial(() async => (await fs.stat(_metadataFile(folder, name).value))?.size ?? 0);

  /// `.noteduo/<folder>/<name>`'s bytes.
  Future<Uint8List> readMetadataFile(String folder, String name) =>
      _serial(() => _read(_metadataFile(folder, name)));

  /// Writes `.noteduo/<folder>/<name>`, the folder made when missing.
  Future<void> writeMetadataFile(String folder, String name, Uint8List bytes) =>
      _serial(() => _write(_metadataFile(folder, name), bytes, mustNotExist: false, validate: false));

  static VaultPath _metadataFolder(String folder) =>
      (folder.isEmpty || folder.contains('/') || folder.startsWith('.')
          ? null
          : Vault.metadataFolder.child(folder)) ??
      (throw VaultInvalidName(folder));

  static VaultPath _metadataFile(String folder, String name) =>
      (name.isEmpty || name.contains('/') || name.startsWith('.')
          ? null
          : _metadataFolder(folder).child(name)) ??
      (throw VaultInvalidName(name));

  /// Makes sure the vault folder and `.noteduo/vault.json` exist, migrating older formats;
  /// the current config. [VaultNewerFormat] for a vault from a newer app.
  Future<VaultConfig> bootstrap() => _serial(() async {
    if (await fs.stat('') == null) {
      await Vault._guard(VaultPath.root, () => fs.createFolder(''));
    }
    final path = _metadataPath(VaultConfig.fileName);
    if (!await _exists(path)) {
      const config = VaultConfig();
      await _writeMetadata(VaultConfig.fileName, config.toJson());
      return config;
    }
    final migration = migrateConfig(decodeText(await _read(path)));
    if (migration.migrated) {
      await _writeMetadata(VaultConfig.fileName, migration.config.toJson());
    }
    return migration.config;
  });
}

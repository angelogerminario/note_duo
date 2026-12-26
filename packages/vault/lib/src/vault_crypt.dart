part of 'vault.dart';

// Encrypted local vaults (vault_encryption.dart has the rules): the cipher applied on every
// read and write, the marker, and converting every file.

/// From this size, encrypting or decrypting runs in a worker isolate.
const _isolateThreshold = 256 * 1024;

/// Top level so the worker's closure takes only the cipher and the bytes.
Future<Uint8List> _transform(VaultFileCipher cipher, Uint8List data, {required bool encrypt}) async {
  if (data.length < _isolateThreshold) return encrypt ? cipher.encrypt(data) : cipher.decrypt(data);
  return Isolate.run(() => encrypt ? cipher.encrypt(data) : cipher.decrypt(data));
}

extension VaultEncryption on Vault {
  /// Installs (or removes) the file cipher, after every call before it.
  Future<void> setCipher(VaultFileCipher? cipher) => _serial(() async => _cipher = cipher);

  bool get isEncrypted => _cipher != null;

  /// Writes the marker (never encrypted), or removes it.
  Future<void> writeEncryptionMarker(VaultEncryptionMarker? marker) => _serial(() async {
        final path = VaultEncryptionMarker.path;
        if (marker != null) {
          await _write(path, encodeText(prettyJson(marker.toJson())), mustNotExist: false, validate: false);
        } else if (await _exists(path)) {
          await Vault._guard(path, () => fs.delete(path.value));
          await _recordOwn(VaultDeleted(path), removed: path);
        }
      });

  /// Encrypts (or decrypts) every file that isn't yet, hidden ones and the trash included
  /// (`.git` excluded), with [cipher] (the vault's key, when decrypting too). One file at a
  /// time, each between other calls, so a write meanwhile is never lost; modification dates
  /// are kept and nothing is reported as changed. Returns how many files changed.
  Future<int> convertAllFiles(
      {required bool encrypt, required VaultFileCipher cipher, VaultConversionProgress? progress}) async {
    final files = await _serial(_allFiles);
    var changed = 0;
    for (final (i, path) in files.indexed) {
      progress?.call(i, files.length);
      if (path == VaultEncryptionMarker.path) continue;
      if (await _serial(() => _convert(path, cipher, encrypt: encrypt))) changed++;
    }
    progress?.call(files.length, files.length);
    return changed;
  }

  /// Files on disk that aren't encrypted (other apps' files in an encrypted vault).
  Future<List<VaultPath>> unencryptedFiles(VaultFileCipher cipher) => _serial(() async => [
        for (final path in await _allFiles())
          if (path != VaultEncryptionMarker.path && !cipher.isEncrypted(await _head(path, cipher))) path,
      ]);

  Future<bool> _convert(VaultPath path, VaultFileCipher cipher, {required bool encrypt}) async {
    final s = await fs.stat(path.value);
    if (s == null || s.isFolder) return false;
    final data = await Vault._guard(path, () => fs.read(path.value));
    if (cipher.isEncrypted(_prefix(data, cipher)) == encrypt) return false;
    final Uint8List converted;
    try {
      converted = await _transform(cipher, data, encrypt: encrypt);
    } on Object catch (e) {
      throw VaultIoError("Couldn't ${encrypt ? 'encrypt' : 'decrypt'} $path: $e");
    }
    await Vault._guard(path, () => fs.write(path.value, converted, modified: s.modified));
    final snap = _snapshot;
    if (snap != null) snap.addAll(await stampsOf(fs, path));
    return true;
  }

  Future<Uint8List> _head(VaultPath path, VaultFileCipher cipher) async {
    try {
      return _prefix(await fs.read(path.value), cipher);
    } on FsException {
      return Uint8List(0);
    }
  }

  static Uint8List _prefix(Uint8List data, VaultFileCipher cipher) =>
      data.length <= cipher.headerLength ? data : Uint8List.sublistView(data, 0, cipher.headerLength);

  /// Every file, hidden ones included, except `.git` at the root, `.DS_Store` and our own
  /// temporary files; sorted. What a link outside the vault leads to isn't the vault's to change.
  Future<List<VaultPath>> _allFiles() async {
    final out = <VaultPath>[];
    final pending = [VaultPath.root];
    while (pending.isNotEmpty) {
      final folder = pending.removeLast();
      final List<FsEntry> entries;
      try {
        entries = await fs.list(folder.value);
      } on FsException {
        continue;
      }
      for (final entry in entries) {
        if (folder.isRoot && entry.name == '.git') continue;
        if (entry.name == '.DS_Store' || entry.name.startsWith('.noteduo-tmp-')) continue;
        final path = folder.child(entry.name);
        if (path == null || await fs.leadsOut(path.value)) continue;
        if (entry.stat.isFolder) {
          pending.add(path);
        } else {
          out.add(path);
        }
      }
    }
    return out..sort();
  }

  Future<Uint8List> _decode(VaultPath path, Uint8List data) async {
    final cipher = _cipher;
    if (cipher == null) return data;
    try {
      return await _transform(cipher, data, encrypt: false);
    } on Object catch (e) {
      throw VaultIoError("Couldn't decrypt $path: $e");
    }
  }

  Future<Uint8List> _encode(VaultPath path, Uint8List data) async {
    final cipher = _cipher;
    if (cipher == null || path == VaultEncryptionMarker.path) return data;
    try {
      return await _transform(cipher, data, encrypt: true);
    } on Object catch (e) {
      throw VaultIoError("Couldn't encrypt $path: $e");
    }
  }
}

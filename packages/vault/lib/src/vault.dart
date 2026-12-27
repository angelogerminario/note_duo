import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'config.dart';
import 'file_system.dart';
import 'folder_look.dart';
import 'io_file_system.dart';
import 'snapshot.dart';
import 'text_decoding.dart';
import 'vault_encryption.dart';
import 'vault_path.dart';
import 'vault_types.dart';
import 'writing_guide.dart';

part 'vault_crypt.dart';
part 'vault_guide.dart';
part 'vault_ops.dart';
part 'vault_trash.dart';
part 'vault_watch.dart';

/// The only way the app touches vault files.
///
/// - Calls run one at a time, in order (a queue).
/// - Writes are atomic ([FileSystem.write]).
/// - Hidden paths (`.noteduo/`, `.obsidian/`, `.trash/`, `.git/`) are left out of listings.
/// - Delete moves to `.trash/` (Obsidian-compatible), never deletes; [VaultTrash.restore] puts back.
/// - [changes] reports our own operations at once and external edits when the watcher sees
///   them (a timer, [hint] from the file presenter, [pollNow] on resume).
/// - New names are validated ([fileNameProblem]); existing oddly named files (from another
///   app) can still be read, written, moved and trashed.
final class Vault {
  Vault(this.fs, {this.pollInterval = const Duration(milliseconds: 2500)});

  final FileSystem fs;

  /// How often the watcher looks for external changes while it runs.
  final Duration pollInterval;

  /// While nobody sees the app it looks once in this many [pollInterval]s ([VaultWatching.watchSeldom]).
  static const seldom = 8;

  /// More external changes than this in one look come as [VaultRescanNeeded].
  static const rescanThreshold = 500;

  static final trashFolder = VaultPath('.trash');

  /// The marker of an encrypted vault, read without a cipher; null for a plain vault.
  static Future<VaultEncryptionMarker?> encryptionMarker(FileSystem fs) async {
    try {
      return VaultEncryptionMarker.decode(await fs.read(VaultEncryptionMarker.path.value));
    } on FsException {
      return null;
    }
  }
  static final metadataFolder = VaultPath('.noteduo');

  Future<void> _tail = Future.value();

  // The file cipher of an encrypted vault (vault_crypt.dart).
  VaultFileCipher? _cipher;

  // Watcher state (vault_watch.dart).
  Snapshot? _snapshot;
  Timer? _pollTimer, _hintTimer;
  bool _watching = false, _seldom = false;
  int _ticks = 0;
  // Delivered synchronously: when an operation's future completes, every listener has had
  // its changes. Closed by close().
  // ignore: close_sinks
  late final _changes =
      StreamController<VaultChange>.broadcast(onListen: startWatching, sync: true);

  /// Runs [body] after every call before it has finished.
  Future<T> _serial<T>(Future<T> Function() body) {
    final result = _tail.then((_) => body());
    _tail = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Runs [body], turning file system errors into [VaultException]s about [path].
  static Future<T> _guard<T>(VaultPath path, Future<T> Function() body) async {
    try {
      return await body();
    } on FsNotFound {
      throw VaultNotFound(path);
    } on FsAlreadyExists {
      throw VaultAlreadyExists(path);
    } on FsDenied catch (e) {
      throw VaultAccessDenied(e.message);
    } on FsFailure catch (e) {
      throw VaultIoError('$path: ${e.message}');
    }
  }

  // Listing.

  /// Every visible file and folder, recursively, sorted. Empty when the vault folder is gone.
  Future<List<VaultItem>> allItems() => _serial(() async {
        final Map<VaultPath, FsStat> found;
        try {
          found = await scanVisible(fs, VaultPath.root);
        } on FsNotFound {
          return const <VaultItem>[];
        }
        return _items(found);
      });

  /// Direct children of [folder].
  Future<List<VaultItem>> items(VaultPath folder) => _serial(() async {
        final s = await fs.stat(folder.value);
        if (s == null) {
          if (folder.isRoot) return const <VaultItem>[];
          throw VaultNotFound(folder);
        }
        if (!s.isFolder) throw VaultIoError('$folder is not a folder');
        return _guard(folder, () async => _items(await scanVisible(fs, folder, recursive: false)));
      });

  static List<VaultItem> _items(Map<VaultPath, FsStat> found) =>
      [for (final e in found.entries) _item(e.key, e.value)]..sort((a, b) => a.path.compareTo(b.path));

  static VaultItem _item(VaultPath path, FsStat s) => VaultItem(
      path, s.isFolder ? VaultItemKind.folder : path.kind,
      modified: s.modified, created: s.created, size: s.isFolder ? 0 : s.size);

  Future<bool> exists(VaultPath path) => _serial(() => _exists(path));

  Future<bool> _exists(VaultPath path) async => await fs.stat(path.value) != null;

  Future<VaultItem> item(VaultPath path) => _serial(() async {
        final s = await fs.stat(path.value);
        if (s == null) throw VaultNotFound(path);
        return _item(path, s);
      });

  // Reading and writing.

  Future<Uint8List> readBytes(VaultPath path) => _serial(() => _read(path));

  /// UTF-8 (BOM dropped), else UTF-16 with a BOM, else Windows-1252; line endings untouched.
  Future<String> readText(VaultPath path) async => decodeText(await readBytes(path));

  Future<Uint8List> _read(VaultPath path) async {
    final s = await fs.stat(path.value);
    if (s == null) throw VaultNotFound(path);
    if (s.isFolder) throw VaultIoError('$path is a folder');
    return _decode(path, await _guard(path, () => fs.read(path.value)));
  }

  /// Writes [bytes], creating missing folders; replaces an existing file.
  Future<void> write(VaultPath path, Uint8List bytes) =>
      _serial(() => _write(path, bytes, mustNotExist: false, validate: true));

  /// UTF-8 without a BOM.
  Future<void> writeText(VaultPath path, String text) => write(path, encodeText(text));

  /// Writes only if nothing is at [path] yet ([VaultAlreadyExists] otherwise).
  Future<void> create(VaultPath path, Uint8List bytes) =>
      _serial(() => _write(path, bytes, mustNotExist: true, validate: true));

  /// [create] with the content of the file at [source] on this device, copied in pieces where the
  /// vault keeps files as they are, so a big one is never whole in memory.
  Future<void> createFromFile(VaultPath path, String source) => _serial(() async {
        final fs = this.fs;
        if (fs is IoFileSystem && _cipher == null) {
          return _place(path, () => fs.copyIn(source, path.value), mustNotExist: true, validate: true);
        }
        return _write(path, await readOutside(source), mustNotExist: true, validate: true);
      });

  /// Adds [bytes] at the end of the file at [path] (a PDF's update, docs/formats/PDF.md), which
  /// must be [length] bytes long as read ([VaultFileChanged] if not, nothing written). In an
  /// encrypted local vault the file is written whole again, encrypted.
  Future<void> append(VaultPath path, Uint8List bytes, {required int length}) => _serial(() async {
        final s = await fs.stat(path.value);
        if (s == null) throw VaultNotFound(path);
        if (s.isFolder) throw VaultIoError('$path is a folder');
        if (_cipher != null) {
          final plain = await _decode(path, await _guard(path, () => fs.read(path.value)));
          if (plain.length != length) throw VaultFileChanged(path);
          final onDisk = await _encode(path, Uint8List.fromList([...plain, ...bytes]));
          await _guard(path, () => fs.write(path.value, onDisk));
        } else {
          if (s.size != length) throw VaultFileChanged(path);
          await _guard(path, () => fs.append(path.value, bytes, length: length));
        }
        await _recordOwn(VaultModified(path), added: [path]);
      });

  Future<void> _write(VaultPath path, Uint8List bytes,
          {required bool mustNotExist, required bool validate}) =>
      _place(path, () async => fs.write(path.value, await _encode(path, bytes)),
          mustNotExist: mustNotExist, validate: validate);

  /// Runs [put], which writes the file at [path], once its folders are there; then reports it.
  Future<void> _place(VaultPath path, Future<void> Function() put,
      {required bool mustNotExist, required bool validate}) async {
    if (path.isRoot) throw const VaultInvalidName('');
    final s = await fs.stat(path.value);
    final existed = s != null;
    if (existed && (s.isFolder || mustNotExist)) throw VaultAlreadyExists(path);
    if (!existed && validate && fileNameProblem(path.name) != null) {
      throw VaultInvalidName(path.name);
    }
    final newFolders = await _missingAncestors(path);
    await _guard(path, () async {
      if (newFolders.isNotEmpty) await fs.createFolder(path.parent!.value);
      await put();
    });
    for (final folder in newFolders) {
      await _recordOwn(VaultCreated(folder));
    }
    await _recordOwn(existed ? VaultModified(path) : VaultCreated(path),
        added: [?newFolders.firstOrNull, path]);
  }

  /// Creates a folder and missing parents; nothing if it exists.
  Future<void> createFolder(VaultPath path) => _serial(() async {
        if (path.isRoot) return;
        final s = await fs.stat(path.value);
        if (s != null) {
          if (s.isFolder) return;
          throw VaultAlreadyExists(path);
        }
        if (fileNameProblem(path.name) != null) throw VaultInvalidName(path.name);
        final created = [...await _missingAncestors(path), path];
        await _guard(path, () => fs.createFolder(path.value));
        for (var i = 0; i < created.length; i++) {
          await _recordOwn(VaultCreated(created[i]), added: [if (i == 0) created[i]]);
        }
      });

  /// Ancestors of [path] that don't exist yet, outermost first (never the root).
  Future<List<VaultPath>> _missingAncestors(VaultPath path) async {
    final missing = <VaultPath>[];
    var current = path.parent;
    while (current != null && !current.isRoot && !await _exists(current)) {
      missing.insert(0, current);
      current = current.parent;
    }
    return missing;
  }
}

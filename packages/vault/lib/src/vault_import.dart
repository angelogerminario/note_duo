import 'dart:convert';
import 'dart:typed_data';

import 'file_names.dart';
import 'vault.dart';
import 'vault_path.dart';
import 'vault_types.dart';

/// A file brought in from outside the vault: its path relative to what was dropped
/// (`photo.png`, or `Trip/a.md` for a dropped folder `Trip`) and its bytes.
typedef ImportedFile = ({String relativePath, Uint8List bytes});

/// A file from outside whose content is fetched only when its turn comes, so many or big ones
/// aren't in memory together: at [path] on this device, or what [read] gives.
final class OutsideFile {
  const OutsideFile.at(this.relativePath, String this.path) : read = null;
  const OutsideFile.read(this.relativePath, Future<Uint8List> Function() this.read) : path = null;

  final String relativePath;
  final String? path;
  final Future<Uint8List> Function()? read;

  String get name => relativePath.split(RegExp(r'[/\\]')).lastWhere((p) => p.isNotEmpty, orElse: () => '');
}

/// What came of bringing files in: the paths `added`, the names that `failed` with the first
/// `error`, and how many hidden ones were `skipped`.
typedef ImportResult = ({List<VaultPath> added, List<String> failed, Object? error, int skipped});

extension VaultImport on Vault {
  /// Copies [files] into [folder] (drops on the file tree), keeping dropped folders:
  /// - every name is cleaned ([incomingName]); a name that collides gets a number
  ///   (`photo 1.png`), and so does a dropped folder whose name is taken (`Trip 1/`, once for
  ///   all its files) — nothing in the vault is replaced
  /// - hidden files and folders (`.DS_Store`, `.git/`) are skipped: junk in a vault
  ///
  /// The paths created, in order. Throws on the first failure (what was copied stays).
  Future<List<VaultPath>> importFiles(List<ImportedFile> files, VaultPath folder) async {
    final result = await bringIn(
      [for (final f in files) OutsideFile.read(f.relativePath, () async => f.bytes)],
      folder,
      stopOnError: true,
    );
    return result.added;
  }

  /// As [importFiles], one file at a time: one that fails is named in the result and the others
  /// still come in. With [stopOnError] the first failure is thrown.
  Future<ImportResult> bringIn(List<OutsideFile> files, VaultPath folder, {bool stopOnError = false}) async {
    final places = _Places(this, folder);
    final added = <VaultPath>[], failed = <String>[];
    Object? firstError;
    var skipped = 0;
    for (final file in files) {
      try {
        final target = await places.of(file.relativePath);
        if (target == null) {
          skipped++;
          continue;
        }
        if (file.path case final path?) {
          await createFromFile(target, path);
        } else {
          await create(target, await file.read!());
        }
        added.add(target);
      } on Object catch (error) {
        if (stopOnError) rethrow;
        failed.add(file.name);
        firstError ??= error;
      }
    }
    return (added: added, failed: failed, error: firstError, skipped: skipped);
  }
}

/// Where incoming files go under [folder]: free names, the folders on the way made.
final class _Places {
  _Places(this.vault, this.folder);

  final Vault vault;
  final VaultPath folder;
  final _renamedRoots = <String, String>{};

  /// Null for a hidden file, or one in a hidden folder.
  Future<VaultPath?> of(String relativePath) async {
    final parts = <String>[];
    for (final part in relativePath.split(RegExp(r'[/\\]'))) {
      if (part.trim().isEmpty) continue;
      final name = incomingName(part);
      if (name == null) return null;
      parts.add(name);
    }
    if (parts.isEmpty) return null;
    final fileName = parts.removeLast();
    var parent = folder;
    if (parts.isNotEmpty) {
      final root = parts.first;
      var rootName = _renamedRoots[root];
      if (rootName == null) {
        final desired = _child(folder, root);
        rootName = await vault.exists(desired) ? (await vault.uniquePath(desired)).name : root;
        _renamedRoots[root] = rootName;
      }
      parts[0] = rootName;
      for (final part in parts) {
        parent = _child(parent, part);
      }
      await vault.createFolder(parent);
    }
    return vault.uniquePath(_child(parent, fileName));
  }

  static VaultPath _child(VaultPath folder, String name) =>
      folder.child(name) ?? (throw VaultInvalidName(name));
}

/// Characters nobody sees, which some disks skip when they compare names (`.g<U+200C>it` is `.git`
/// there) and which can turn a name around (`U+202E`). The joiner in an emoji (U+200D) may stay.
final _unseen = RegExp('[\u200b\u200c\u200e\u200f\u202a-\u202e\u2060\u2066-\u2069\u206a-\u206f\ufeff]');
final _joiner = RegExp('\u200d');

/// Windows' short name of `.git`.
final _shortGit = RegExp(r'^git~\d+$', caseSensitive: false);
final _endDots = RegExp(r'[. ]+$');

/// The most UTF-8 bytes of a name: a disk takes 255, a number may be added (` 12`).
const _nameBytes = 240;

/// The name of a file or folder from outside as it is written in the vault ([cleanFileName], its
/// extension kept however long the name); null for one that is hidden, or `.git` on some disk
/// (internal 1980).
String? incomingName(String raw) {
  final seen = raw.replaceAll(_unseen, '').trim();
  if (seen.replaceAll(_joiner, '').startsWith('.')) return null;
  var name = nfc(cleanFileName(_cut(seen), keepExtension: true)).replaceFirst(_endDots, '');
  if (name.startsWith('.') || _shortGit.hasMatch(name.replaceAll(_joiner, ''))) return null;
  if (name.isEmpty) name = 'Untitled';
  return name;
}

/// [name] short enough, cut before its extension.
String _cut(String name) {
  if (utf8.encode(name).length <= _nameBytes && name.length <= cleanFileNameLimit) return name;
  final dot = name.lastIndexOf('.');
  final ext = dot > 0 && name.length - dot <= 16 ? name.substring(dot) : '';
  final room = _nameBytes - utf8.encode(ext).length;
  final out = StringBuffer();
  var bytes = 0;
  for (final rune in name.substring(0, name.length - ext.length).runes) {
    final c = String.fromCharCode(rune);
    bytes += utf8.encode(c).length;
    if (bytes > room || out.length + c.length + ext.length > cleanFileNameLimit) break;
    out.write(c);
  }
  return '${out.toString().trimRight()}$ext';
}

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'disk_spelling.dart';
import 'file_system.dart';
import 'io_errors.dart';
import 'windows_names.dart';

/// [FileSystem] over dart:io, rooted at [root]. Works on the app's own folders and on a folder
/// picked in Files once the native side has started access.
///
/// Writes go to a temporary sibling, are flushed to disk, then renamed over the target. There
/// is no creation date: dart:io doesn't expose birth time.
final class IoFileSystem implements FileSystem {
  IoFileSystem(this.root, {this.flush = true});

  /// The vault folder.
  final String root;

  /// fsync each write before the rename (about 40 ms a write on a phone).
  final bool flush;

  static final _random = Random();

  String _abs(String path) => path.isEmpty ? root : '$root/$path';

  static final _tellsSpellingsApart = !Platform.isMacOS && !Platform.isIOS;

  /// Where [path] is on the disk, or would be.
  Future<String> _find(String path) async => path.isEmpty || !_tellsSpellingsApart
      ? _abs(path)
      : spelledOnDisk(
          root,
          path,
          exists: (p) async =>
              await FileSystemEntity.type(p, followLinks: false) != FileSystemEntityType.notFound,
          names: (folder) async => !await Directory(folder).exists()
              ? const []
              : [await for (final e in Directory(folder).list(followLinks: false)) listedName(e.path, windows: Platform.isWindows)],
        );

  /// Where something new called [path] goes: its folder as the disk spells it, its name as asked.
  Future<String> _findNew(String path) async {
    final slash = path.lastIndexOf('/');
    return slash < 0 ? _abs(path) : '${await _find(path.substring(0, slash))}/${path.substring(slash + 1)}';
  }

  @override
  Future<FsStat?> stat(String path) async {
    final s = await FileStat.stat(await _find(path));
    return _convert(s);
  }

  static FsStat? _convert(FileStat s) => switch (s.type) {
        FileSystemEntityType.notFound => null,
        FileSystemEntityType.directory => FsStat(isFolder: true, modified: s.modified),
        FileSystemEntityType.file => FsStat(isFolder: false, modified: s.modified, size: s.size),
        // A pipe, a socket: reading one may never end.
        _ => null,
      };

  @override
  Future<List<FsEntry>> list(String path) => _guard(path, () async {
        final dir = Directory(await _find(path));
        if (!await dir.exists()) throw FsNotFound(path, 'not a folder');
        final out = <FsEntry>[];
        _LinkTrail? trail;
        await for (final e in dir.list(followLinks: false)) {
          final name = listedName(e.path, windows: Platform.isWindows);
          final s = _convert(await FileStat.stat(e.path));
          if (s != null && s.isFolder && e is Link && !await (trail ??= await _LinkTrail.to(root, dir.path)).mayFollow(e)) {
            continue;
          }
          if (s != null) out.add(FsEntry(name, s));
        }
        return out;
      });

  @override
  Future<Uint8List> read(String path) => _guard(path, () async {
        final at = await _find(path);
        final s = await FileStat.stat(at);
        if (s.type == FileSystemEntityType.directory) throw FsFailure(path, 'is a folder');
        // Also what dart:io says of a device (a link to `/dev/zero`), which it would read without end.
        if (s.type == FileSystemEntityType.notFound) throw FsNotFound(path);
        if (_convert(s) == null) throw FsFailure(path, 'not a file');
        return File(at).readAsBytes();
      });

  @override
  Future<bool> leadsOut(String path) async {
    final at = await _find(path);
    if (!await FileSystemEntity.isLink(at)) return false;
    try {
      return !_holds(await Directory(root).resolveSymbolicLinks(), await Link(at).resolveSymbolicLinks());
    } on FileSystemException {
      return true; // a link to nothing
    }
  }

  @override
  Future<bool> isLink(String path) async => FileSystemEntity.isLink(await _find(path));

  @override
  Future<void> write(String path, Uint8List bytes, {DateTime? modified}) => _replace(path, (file) async {
        await file.writeAsBytes(bytes, flush: flush);
        if (modified != null) await file.setLastModified(modified);
      });

  /// Writes what is in the file at [source], outside the vault, to [path], a piece at a time. Only
  /// the content comes: no permissions, no locks, no notes of the system about it.
  Future<void> copyIn(String source, String path) => _replace(path, (file) async {
        final from = await (await _outside(source)).open();
        try {
          final to = await file.open(mode: FileMode.write);
          try {
            final piece = Uint8List(1 << 20);
            for (int n; (n = await from.readInto(piece)) > 0;) {
              await to.writeFrom(piece, 0, n);
            }
            if (flush) await to.flush();
          } finally {
            await to.close();
          }
        } finally {
          await from.close();
        }
      });

  /// Has [fill] write a temporary sibling of [path], then puts it in [path]'s place.
  Future<void> _replace(String path, Future<void> Function(File temp) fill) => _guard(path, () async {
        // A link to a file stays one: what it points at is written.
        var target = await _find(path);
        if (await FileSystemEntity.isLink(target) && await File(target).exists()) {
          target = withSlashes(await File(target).resolveSymbolicLinks(), windows: Platform.isWindows);
        }
        final slash = target.lastIndexOf('/');
        final temp = '${target.substring(0, slash + 1)}.noteduo-tmp-'
            '${_random.nextInt(1 << 32).toRadixString(36)}-${target.substring(slash + 1)}';
        final file = File(temp);
        try {
          await fill(file);
          await whileShared(() => file.rename(target));
        } catch (_) {
          if (await file.exists()) await file.delete();
          rethrow;
        }
      });

  @override
  Future<void> append(String path, Uint8List bytes, {required int length}) => _guard(path, () async {
        final file = await File(await _find(path)).open(mode: FileMode.append);
        try {
          if (await file.length() != length) throw FsFailure(path, 'changed since it was read');
          await file.writeFrom(bytes);
          if (flush) await file.flush();
        } finally {
          await file.close();
        }
      });

  @override
  Future<void> createFolder(String path) =>
      _guard(path, () async => Directory(await _find(path)).create(recursive: true));

  @override
  Future<void> move(String from, String to) => _guard(from, () async {
        final source = await _find(from), target = await _findNew(to);
        final type = await FileSystemEntity.type(source, followLinks: false);
        if (type == FileSystemEntityType.notFound) throw FsNotFound(from);
        if (type == FileSystemEntityType.directory) {
          await whileShared(() => Directory(source).rename(target));
        } else {
          await whileShared(() => File(source).rename(target));
        }
      });

  @override
  Future<void> delete(String path) => _guard(path, () async {
        final at = await _find(path);
        final type = await FileSystemEntity.type(at, followLinks: false);
        if (type == FileSystemEntityType.notFound) return;
        if (type == FileSystemEntityType.directory) {
          await whileShared(() => Directory(at).delete(recursive: true));
        } else {
          await whileShared(() => File(at).delete());
        }
      });

  @override
  Future<void> deleteEmptyFolder(String path) => _guard(path, () async {
        final folder = Directory(await _find(path));
        if (!await folder.exists() || !await folder.list(followLinks: false).isEmpty) return;
        await whileShared(folder.delete);
      });

  static Future<T> _guard<T>(String path, Future<T> Function() body) async {
    try {
      return await body();
    } on FsException {
      rethrow;
    } on FileSystemException catch (e) {
      final message = e.osError?.message ?? e.message;
      throw switch (fsErrorKind(e.osError?.errorCode, notFound: e is PathNotFoundException)) {
        FsErrorKind.notFound => FsNotFound(path, message),
        FsErrorKind.exists => FsAlreadyExists(path, message),
        FsErrorKind.denied => FsDenied(path, message),
        FsErrorKind.other => FsFailure(path, message),
      };
    }
  }
}

/// Refuses [source], outside any vault, unless it is a file: a pipe or a device may never end.
Future<File> _outside(String source) async {
  if (await FileSystemEntity.type(source) != FileSystemEntityType.file) {
    throw FsFailure(source, 'it is gone or not a file');
  }
  return File(source);
}

/// All of the file at [source], outside the vault.
Future<Uint8List> readOutside(String source) =>
    IoFileSystem._guard(source, () async => (await _outside(source)).readAsBytes());

/// Whether the resolved path [inner] is [outer] or inside it.
bool _holds(String outer, String inner) {
  final slash = Platform.pathSeparator;
  return inner == outer || inner.startsWith(outer.endsWith(slash) ? outer : '$outer$slash');
}

/// The folders on the way to a listed one, as they really are: a link back to any of them, followed,
/// would show the vault inside itself, over and over.
final class _LinkTrail {
  _LinkTrail(this._folders, this._links);

  /// Links followed one inside another. Folders full of links to each other would else show in every order.
  static const _most = 3;

  final List<String> _folders;
  final int _links;

  static Future<_LinkTrail> to(String root, String folder) async {
    final folders = [await Directory(root).resolveSymbolicLinks()];
    var links = 0;
    final at = StringBuffer(root);
    for (final part in folder.substring(root.length).split(Platform.isWindows ? RegExp(r'[/\\]') : '/')) {
      if (part.isEmpty) continue;
      at.write('/$part');
      if (await FileSystemEntity.isLink('$at')) links++;
      folders.add(await Directory('$at').resolveSymbolicLinks());
    }
    return _LinkTrail(folders, links);
  }

  Future<bool> mayFollow(Link link) async {
    if (_links >= _most) return false;
    final to = await link.resolveSymbolicLinks();
    return !_folders.any((folder) => _holds(to, folder));
  }
}

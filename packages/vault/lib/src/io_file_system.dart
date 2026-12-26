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
        _ => FsStat(isFolder: false, modified: s.modified, size: s.size),
      };

  @override
  Future<List<FsEntry>> list(String path) => _guard(path, () async {
        final dir = Directory(await _find(path));
        if (!await dir.exists()) throw FsNotFound(path, 'not a folder');
        final out = <FsEntry>[];
        await for (final e in dir.list(followLinks: false)) {
          final name = listedName(e.path, windows: Platform.isWindows);
          final s = _convert(await FileStat.stat(e.path));
          if (s != null && s.isFolder && e is Link && await _leadsBack(dir, e)) continue;
          if (s != null) out.add(FsEntry(name, s));
        }
        return out;
      });

  /// Whether [link] points at the folder it is in or one around it: followed, it would show the
  /// vault inside itself, over and over.
  static Future<bool> _leadsBack(Directory folder, Link link) async {
    final to = await link.resolveSymbolicLinks(), here = await folder.resolveSymbolicLinks();
    final slash = Platform.pathSeparator;
    return here == to || here.startsWith(to.endsWith(slash) ? to : '$to$slash');
  }

  @override
  Future<Uint8List> read(String path) => _guard(path, () async {
        final at = await _find(path);
        if (await FileSystemEntity.isDirectory(at)) throw FsFailure(path, 'is a folder');
        return File(at).readAsBytes();
      });

  @override
  Future<void> write(String path, Uint8List bytes, {DateTime? modified}) => _guard(path, () async {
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
          await file.writeAsBytes(bytes, flush: flush);
          if (modified != null) await file.setLastModified(modified);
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

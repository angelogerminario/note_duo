import 'dart:typed_data';

import 'file_system.dart';
import 'vault_path.dart' show nfc;

final class _Node {
  _Node.folder(this.name, this.created)
      : isFolder = true,
        bytes = null,
        modified = created;
  _Node.file(this.name, this.bytes, this.created)
      : isFolder = false,
        modified = created;

  /// The name as written (lookups may ignore case).
  String name;
  final bool isFolder;
  Uint8List? bytes;
  DateTime modified;
  final DateTime created;
}

/// An in-memory [FileSystem] for tests. Like APFS, names are found whatever their Unicode
/// normalization (`Café` composed or decomposed) and keep their spelling; with
/// [caseInsensitive], `note.md` and `Note.md` are the same file too (APFS on a Mac).
final class MemoryFileSystem implements FileSystem {
  MemoryFileSystem({this.caseInsensitive = false, DateTime Function()? clock})
      : _clock = clock ?? _ticking() {
    _nodes[''] = _Node.folder('', _clock());
  }

  final bool caseInsensitive;
  final DateTime Function() _clock;
  final _nodes = <String, _Node>{};

  /// A clock moving 1 ms per call from a fixed instant, so every write changes mtime.
  static DateTime Function() _ticking() {
    var t = DateTime.utc(2026, 11, 23).millisecondsSinceEpoch;
    return () => DateTime.fromMillisecondsSinceEpoch(t++, isUtc: true);
  }

  String _key(String path) {
    final n = nfc(path);
    return caseInsensitive ? n.toLowerCase() : n;
  }
  String _parentOf(String path) {
    final slash = path.lastIndexOf('/');
    return slash < 0 ? '' : path.substring(0, slash);
  }

  String _nameOf(String path) => path.substring(path.lastIndexOf('/') + 1);

  _Node _folder(String path) {
    final node = _nodes[_key(path)];
    if (node == null) throw FsNotFound(path);
    if (!node.isFolder) throw FsFailure(path, 'not a folder');
    return node;
  }

  FsStat _stat(_Node n) => FsStat(
      isFolder: n.isFolder, modified: n.modified, size: n.bytes?.length ?? 0, created: n.created);

  @override
  Future<FsStat?> stat(String path) async {
    final n = _nodes[_key(path)];
    return n == null ? null : _stat(n);
  }

  @override
  Future<List<FsEntry>> list(String path) async {
    _folder(path);
    final prefix = path.isEmpty ? '' : '${_key(path)}/';
    return [
      for (final MapEntry(:key, :value) in _nodes.entries)
        if (key.isNotEmpty && key.startsWith(prefix) && !key.substring(prefix.length).contains('/'))
          FsEntry(value.name, _stat(value)),
    ];
  }

  @override
  Future<Uint8List> read(String path) async {
    final n = _nodes[_key(path)];
    if (n == null) throw FsNotFound(path);
    if (n.isFolder) throw FsFailure(path, 'is a folder');
    return Uint8List.fromList(n.bytes!);
  }

  @override
  Future<void> append(String path, Uint8List bytes, {required int length}) async {
    final n = _nodes[_key(path)];
    if (n == null) throw FsNotFound(path);
    if (n.isFolder) throw FsFailure(path, 'is a folder');
    if (n.bytes!.length != length) throw FsFailure(path, 'changed since it was read');
    n
      ..bytes = Uint8List.fromList([...n.bytes!, ...bytes])
      ..modified = _clock();
  }

  @override
  Future<void> write(String path, Uint8List bytes, {DateTime? modified}) async {
    _folder(_parentOf(path));
    final existing = _nodes[_key(path)];
    if (existing != null) {
      if (existing.isFolder) throw FsFailure(path, 'is a folder');
      existing
        ..bytes = Uint8List.fromList(bytes)
        ..modified = modified ?? _clock();
      return;
    }
    _nodes[_key(path)] = _Node.file(_nameOf(path), Uint8List.fromList(bytes), modified ?? _clock());
  }

  @override
  Future<bool> leadsOut(String path) async => false;

  @override
  Future<bool> isLink(String path) async => false;

  @override
  Future<void> createFolder(String path) async {
    if (path.isEmpty) return;
    final existing = _nodes[_key(path)];
    if (existing != null) {
      if (!existing.isFolder) throw FsAlreadyExists(path, 'a file is there');
      return;
    }
    await createFolder(_parentOf(path));
    _nodes[_key(path)] = _Node.folder(_nameOf(path), _clock());
  }

  @override
  Future<void> move(String from, String to) async {
    final node = _nodes[_key(from)];
    if (node == null) throw FsNotFound(from);
    final sameItem = _key(from) == _key(to);
    if (!sameItem && _nodes.containsKey(_key(to))) throw FsAlreadyExists(to);
    _folder(_parentOf(to));
    final fromKey = _key(from), toKey = _key(to);
    final moved = <String, _Node>{};
    _nodes.removeWhere((k, v) {
      if (k == fromKey || k.startsWith('$fromKey/')) {
        moved['$toKey${k.substring(fromKey.length)}'] = v;
        return true;
      }
      return false;
    });
    node.name = _nameOf(to);
    _nodes.addAll(moved);
  }

  @override
  Future<void> delete(String path) async {
    final k = _key(path);
    _nodes.removeWhere((key, _) => key == k || key.startsWith('$k/'));
  }

  @override
  Future<void> deleteEmptyFolder(String path) async {
    final k = _key(path);
    if (_nodes[k]?.isFolder != true || _nodes.keys.any((key) => key.startsWith('$k/'))) return;
    _nodes.remove(k);
  }
}

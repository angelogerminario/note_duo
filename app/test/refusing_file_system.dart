import 'dart:typed_data';

import 'package:vault/vault.dart';

/// [_files], refusing to change what [refuses] says (its path): a full disk, a drive gone.
final class RefusingFileSystem implements FileSystem {
  RefusingFileSystem(this._files, this.refuses, {this.readsAfter});

  final FileSystem _files;
  bool Function(String path) refuses;

  /// What reading a file waits for: a slow disk.
  final Future<void>? Function()? readsAfter;

  /// How many changes were refused.
  int refused = 0;

  void _check(String path) {
    if (!refuses(path)) return;
    refused++;
    throw FsFailure(path, 'No space left on device');
  }

  @override
  Future<FsStat?> stat(String path) => _files.stat(path);

  @override
  Future<List<FsEntry>> list(String path) => _files.list(path);

  @override
  Future<Uint8List> read(String path) async {
    if (readsAfter?.call() case final wait?) await wait;
    return _files.read(path);
  }

  @override
  Future<void> write(String path, Uint8List bytes, {DateTime? modified}) async {
    _check(path);
    await _files.write(path, bytes, modified: modified);
  }

  @override
  Future<void> append(String path, Uint8List bytes, {required int length}) async {
    _check(path);
    await _files.append(path, bytes, length: length);
  }

  @override
  Future<bool> leadsOut(String path) => _files.leadsOut(path);

  @override
  Future<bool> isLink(String path) => _files.isLink(path);

  @override
  Future<void> createFolder(String path) => _files.createFolder(path);

  @override
  Future<void> move(String from, String to) async {
    _check(to);
    await _files.move(from, to);
  }

  @override
  Future<void> delete(String path) => _files.delete(path);

  @override
  Future<void> deleteEmptyFolder(String path) => _files.deleteEmptyFolder(path);
}

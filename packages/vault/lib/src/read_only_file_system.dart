import 'dart:typed_data';

import 'file_system.dart';

/// A [FileSystem] that reads through [inner] and refuses every change with [FsDenied] (which
/// the vault reports as `VaultAccessDenied`).
///
/// The app opens a picked folder it can't write to (a read-only disk) through this, so nothing is
/// tried there: no `.noteduo/`, no temporary file, no note.
final class ReadOnlyFileSystem implements FileSystem {
  const ReadOnlyFileSystem(this.inner);

  final FileSystem inner;

  @override
  Future<FsStat?> stat(String path) => inner.stat(path);

  @override
  Future<List<FsEntry>> list(String path) => inner.list(path);

  @override
  Future<Uint8List> read(String path) => inner.read(path);

  @override
  Future<void> write(String path, Uint8List bytes, {DateTime? modified}) => _refuse(path);

  @override
  Future<void> append(String path, Uint8List bytes, {required int length}) => _refuse(path);

  @override
  Future<bool> leadsOut(String path) => inner.leadsOut(path);

  @override
  Future<bool> isLink(String path) => inner.isLink(path);

  @override
  Future<void> createFolder(String path) => _refuse(path);

  @override
  Future<void> move(String from, String to) => _refuse(from);

  @override
  Future<void> delete(String path) => _refuse(path);

  @override
  Future<void> deleteEmptyFolder(String path) => _refuse(path);

  static Future<void> _refuse(String path) =>
      Future.error(FsDenied(path, 'the vault is open read-only'));
}

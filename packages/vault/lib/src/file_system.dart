import 'dart:typed_data';

/// What the vault needs from a file system, rooted at the vault folder. Paths are
/// vault-relative POSIX strings (`''` = the root), spelled as on disk.
///
/// Implementations: `IoFileSystem` (dart:io: the app's own folders and picked folders once
/// access is started, internal ALTERNATIVES 5), `MemoryFileSystem` (tests), and later the
/// coordinated one over the `vault_access` channel (folders other apps write: iCloud Drive,
/// Obsidian). Async so a channel-backed one fits; the vault serialises calls.
abstract interface class FileSystem {
  /// Null when nothing is at [path].
  Future<FsStat?> stat(String path);

  /// Direct children of a folder, hidden ones included. Throws [FsNotFound] when [path]
  /// isn't a folder.
  Future<List<FsEntry>> list(String path);

  Future<Uint8List> read(String path);

  /// Replaces or creates the file atomically (readers see the old or the new bytes, never
  /// part); the parent folder must exist. [modified] keeps that modification date (turning
  /// encryption on or off rewrites files without changing what they say).
  Future<void> write(String path, Uint8List bytes, {DateTime? modified});

  /// Adds [bytes] at the end of the file at [path], which must be [length] bytes long now
  /// ([FsFailure] if not: nothing is written). Not atomic: for a PDF's update, which the PDF's
  /// reader cuts off when it is unfinished (docs/formats/PDF.md).
  Future<void> append(String path, Uint8List bytes, {required int length});

  /// Whether [path] is a link to something outside the vault's folder.
  Future<bool> leadsOut(String path);

  /// Whether [path] itself is a link, wherever it leads.
  Future<bool> isLink(String path);

  /// Creates a folder and missing parents; nothing if it exists.
  Future<void> createFolder(String path);

  /// Moves a file or folder; [to] must not exist, its parent must.
  Future<void> move(String from, String to);

  /// Deletes a file or a folder with its contents (the vault itself only trashes; this is
  /// for temporary files and the trash's own housekeeping).
  Future<void> delete(String path);

  /// Deletes the folder at [path] if nothing at all is in it, links to nowhere included.
  Future<void> deleteEmptyFolder(String path);
}

final class FsStat {
  const FsStat({required this.isFolder, required this.modified, this.size = 0, this.created});

  final bool isFolder;
  final DateTime modified;

  /// Bytes (0 for folders).
  final int size;

  /// Null where the platform doesn't say (dart:io has no birth time).
  final DateTime? created;
}

final class FsEntry {
  const FsEntry(this.name, this.stat);

  final String name;
  final FsStat stat;
}

sealed class FsException implements Exception {
  const FsException(this.path, [this.message = '']);
  final String path;
  final String message;

  @override
  String toString() => '$runtimeType($path${message.isEmpty ? '' : ': $message'})';
}

final class FsNotFound extends FsException {
  const FsNotFound(super.path, [super.message]);
}

final class FsAlreadyExists extends FsException {
  const FsAlreadyExists(super.path, [super.message]);
}

final class FsDenied extends FsException {
  const FsDenied(super.path, [super.message]);
}

final class FsFailure extends FsException {
  const FsFailure(super.path, [super.message]);
}

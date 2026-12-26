import 'vault_path.dart';

/// A file or folder of the vault.
final class VaultItem {
  const VaultItem(this.path, this.kind, {required this.modified, this.created, this.size = 0});

  final VaultPath path;
  final VaultItemKind kind;
  final DateTime modified;

  /// Null where the file system doesn't say.
  final DateTime? created;

  /// Bytes; 0 for folders.
  final int size;

  bool get isFolder => kind == VaultItemKind.folder;

  @override
  String toString() => 'VaultItem($path, ${kind.name}, $size B)';
}

/// A change in the vault.
///
/// Folder operations come per item, so consumers never need prefix logic: moving a folder
/// gives [VaultMoved] for the folder, then for everything inside; trashing one gives
/// [VaultDeleted] for everything inside (deepest first), then the folder; writing into missing
/// folders gives [VaultCreated] for each new folder first. Our own operations come at once,
/// external edits when the watcher notices. `.noteduo/*.json` changes are reported too.
sealed class VaultChange {
  const VaultChange();
}

final class VaultCreated extends VaultChange {
  const VaultCreated(this.path);
  final VaultPath path;
  @override
  bool operator ==(Object other) => other is VaultCreated && other.path == path;
  @override
  int get hashCode => Object.hash('c', path);
  @override
  String toString() => 'created($path)';
}

final class VaultModified extends VaultChange {
  const VaultModified(this.path);
  final VaultPath path;
  @override
  bool operator ==(Object other) => other is VaultModified && other.path == path;
  @override
  int get hashCode => Object.hash('m', path);
  @override
  String toString() => 'modified($path)';
}

final class VaultDeleted extends VaultChange {
  const VaultDeleted(this.path);
  final VaultPath path;
  @override
  bool operator ==(Object other) => other is VaultDeleted && other.path == path;
  @override
  int get hashCode => Object.hash('d', path);
  @override
  String toString() => 'deleted($path)';
}

final class VaultMoved extends VaultChange {
  const VaultMoved(this.from, this.to);
  final VaultPath from, to;
  @override
  bool operator ==(Object other) => other is VaultMoved && other.from == from && other.to == to;
  @override
  int get hashCode => Object.hash(from, to);
  @override
  String toString() => 'moved($from → $to)';
}

/// Too many changes to describe (a sync dump, the folder replaced): rescan.
final class VaultRescanNeeded extends VaultChange {
  const VaultRescanNeeded();
  @override
  bool operator ==(Object other) => other is VaultRescanNeeded;
  @override
  int get hashCode => 7;
  @override
  String toString() => 'rescanNeeded';
}

sealed class VaultException implements Exception {
  const VaultException();
}

final class VaultNotFound extends VaultException {
  const VaultNotFound(this.path);
  final VaultPath path;
  @override
  bool operator ==(Object other) => other is VaultNotFound && other.path == path;
  @override
  int get hashCode => path.hashCode;
  @override
  String toString() => 'VaultNotFound($path)';
}

final class VaultAlreadyExists extends VaultException {
  const VaultAlreadyExists(this.path);
  final VaultPath path;
  @override
  bool operator ==(Object other) => other is VaultAlreadyExists && other.path == path;
  @override
  int get hashCode => path.hashCode;
  @override
  String toString() => 'VaultAlreadyExists($path)';
}

final class VaultInvalidName extends VaultException {
  const VaultInvalidName(this.name);
  final String name;
  @override
  bool operator ==(Object other) => other is VaultInvalidName && other.name == name;
  @override
  int get hashCode => name.hashCode;
  @override
  String toString() => 'VaultInvalidName("$name")';
}

/// A file isn't as it was read any more (another app or device changed it): nothing was
/// written (`Vault.append`).
final class VaultFileChanged extends VaultException {
  const VaultFileChanged(this.path);
  final VaultPath path;
  @override
  String toString() => 'VaultFileChanged($path)';
}

final class VaultAccessDenied extends VaultException {
  const VaultAccessDenied(this.message);
  final String message;
  @override
  String toString() => 'VaultAccessDenied($message)';
}

final class VaultIoError extends VaultException {
  const VaultIoError(this.message);
  final String message;
  @override
  String toString() => 'VaultIoError($message)';
}

/// The vault was written by a newer app (`.noteduo/vault.json` formatVersion).
final class VaultNewerFormat extends VaultException {
  const VaultNewerFormat(this.version);
  final int version;
  @override
  bool operator ==(Object other) => other is VaultNewerFormat && other.version == version;
  @override
  int get hashCode => version;
  @override
  String toString() => 'VaultNewerFormat($version)';
}

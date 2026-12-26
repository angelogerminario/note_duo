import 'file_system.dart';
import 'folder_look.dart';
import 'vault_path.dart';
import 'vault_types.dart';

/// What the watcher remembers about a file to notice external changes.
final class FileStamp {
  const FileStamp({required this.modified, this.size = 0, this.isFolder = false});

  final DateTime modified;
  final int size;
  final bool isFolder;

  @override
  bool operator ==(Object other) =>
      other is FileStamp && other.modified == modified && other.size == size && other.isFolder == isFolder;

  @override
  int get hashCode => Object.hash(modified, size, isFolder);

  static FileStamp of(FsStat s) =>
      FileStamp(modified: s.modified, size: s.isFolder ? 0 : s.size, isFolder: s.isFolder);
}

typedef Snapshot = Map<VaultPath, FileStamp>;

/// Paths the watcher tracks: visible items, `.noteduo/*.json` and folders' looks
/// ([FolderLook.fileName]).
bool isTracked(VaultPath path) {
  if (!path.isHidden || FolderLook.isFile(path)) return true;
  final parts = path.components;
  return parts.length == 2 && parts[0] == '.noteduo' && path.extension == 'json';
}

/// Visible entries under [folder] (recursively with [recursive]), as path → stat; with
/// [looks], the folders' look files too.
Future<Map<VaultPath, FsStat>> scanVisible(
  FileSystem fs,
  VaultPath folder, {
  bool recursive = true,
  bool looks = false,
}) async {
  final out = <VaultPath, FsStat>{};
  final pending = [folder];
  while (pending.isNotEmpty) {
    final dir = pending.removeLast();
    for (final e in await fs.list(dir.value)) {
      if (e.name.startsWith('.')) {
        if (looks && e.name == FolderLook.fileName && !e.stat.isFolder && !dir.isRoot) {
          if (dir.child(e.name) case final path?) out[path] = e.stat;
        }
        continue;
      }
      final path = dir.child(e.name);
      if (path == null) continue;
      out[path] = e.stat;
      if (recursive && e.stat.isFolder) pending.add(path);
    }
  }
  return out;
}

/// Everything the watcher tracks, from the file system. Empty if the vault folder is gone.
Future<Snapshot> takeSnapshot(FileSystem fs) async {
  final out = <VaultPath, FileStamp>{};
  try {
    for (final MapEntry(:key, :value) in (await scanVisible(fs, VaultPath.root, looks: true)).entries) {
      out[key] = FileStamp.of(value);
    }
  } on FsException {
    return out;
  }
  try {
    final meta = VaultPath('.noteduo');
    for (final e in await fs.list(meta.value)) {
      final path = meta.child(e.name);
      if (path != null && !e.stat.isFolder && isTracked(path)) out[path] = FileStamp.of(e.stat);
    }
  } on FsException {
    // no .noteduo yet
  }
  return out;
}

/// Stamps of one tracked path and, for a folder, everything visible inside it.
Future<Snapshot> stampsOf(FileSystem fs, VaultPath path) async {
  if (!isTracked(path)) return const {};
  final s = await fs.stat(path.value);
  if (s == null) return const {};
  final out = <VaultPath, FileStamp>{path: FileStamp.of(s)};
  if (s.isFolder) {
    for (final MapEntry(:key, :value) in (await scanVisible(fs, path, looks: true)).entries) {
      out[key] = FileStamp.of(value);
    }
  }
  return out;
}

/// Changes between two snapshots: pure, so it is tested directly.
///
/// A deleted file and a created file with the same size, mtime and extension are one move
/// (renames keep both), when the pairing is unambiguous. Deletions come children first,
/// creations parents first; folder mtimes are ignored.
List<VaultChange> diffSnapshots(Snapshot old, Snapshot next) {
  final deleted = <VaultPath>[], created = <VaultPath>[], modified = <VaultPath>[];
  old.forEach((path, before) {
    final after = next[path];
    if (after == null) {
      deleted.add(path);
    } else if (before.isFolder != after.isFolder) {
      deleted.add(path);
      created.add(path);
    } else if (!after.isFolder && (before.modified != after.modified || before.size != after.size)) {
      modified.add(path);
    }
  });
  for (final path in next.keys) {
    if (!old.containsKey(path)) created.add(path);
  }

  String? moveKey(VaultPath p, FileStamp s) =>
      s.isFolder ? null : '${s.size}|${s.modified.microsecondsSinceEpoch}|${p.extension}';
  Map<String, List<VaultPath>> group(Iterable<VaultPath> paths, Snapshot snap) {
    final out = <String, List<VaultPath>>{};
    for (final p in paths) {
      final k = moveKey(p, snap[p]!);
      if (k != null) (out[k] ??= []).add(p);
    }
    return out;
  }

  final deletedByKey = group(deleted.where((p) => !next.containsKey(p)), old);
  final createdByKey = group(created.where((p) => !old.containsKey(p)), next);
  final moves = <(VaultPath, VaultPath)>[];
  deletedByKey.forEach((k, sources) {
    final targets = createdByKey[k];
    if (sources.length == 1 && targets != null && targets.length == 1) {
      moves.add((sources.single, targets.single));
    }
  });
  final movedFrom = {for (final m in moves) m.$1}, movedTo = {for (final m in moves) m.$2};

  int byKey(VaultPath a, VaultPath b) => a.key.compareTo(b.key);
  return [
    for (final m in moves..sort((a, b) => a.$1.compareTo(b.$1))) VaultMoved(m.$1, m.$2),
    for (final p in deleted.where((p) => !movedFrom.contains(p)).toList()..sort((a, b) => byKey(b, a)))
      VaultDeleted(p),
    for (final p in created.where((p) => !movedTo.contains(p)).toList()..sort(byKey)) VaultCreated(p),
    for (final p in modified..sort()) VaultModified(p),
  ];
}

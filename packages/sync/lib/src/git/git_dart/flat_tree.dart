// A commit's files as one flat map, which is how merges and status compare trees. Keys are
// NFC ("Città.md" typed on a Mac and on an iPhone is the same file); entries keep the path
// as stored, so untouched names round-trip byte for byte.
import 'package:git_dart/git_dart.dart';
import 'package:vault/vault.dart' show nfc;

import '../git_types.dart';

final class FlatEntry {
  const FlatEntry(this.path, this.mode, this.id);
  final String path;
  final FileMode mode;
  final ObjectId id;

  bool get isFile => mode.isBlob;

  GitEntry get public => GitEntry(path, publicMode(mode), GitId(id.hex));

  @override
  bool operator ==(Object other) => other is FlatEntry && other.path == path && other.mode == mode && other.id == id;
  @override
  int get hashCode => Object.hash(path, mode, id);
  @override
  String toString() => '$path@${id.hex.substring(0, 7)}';
}

typedef FlatTree = Map<String, FlatEntry>;

/// The comparison key for a path.
String pathKey(String path) => nfc(path);

GitFileMode publicMode(FileMode mode) => switch (mode) {
      FileMode.executableFile => GitFileMode.executable,
      FileMode.symlink => GitFileMode.symlink,
      FileMode.submodule => GitFileMode.submodule,
      _ => GitFileMode.file,
    };

ObjectId oid(GitId id) => ObjectId.fromHex(id.hex);
GitId gid(ObjectId id) => GitId(id.hex);

/// Every file (blob, symlink, submodule) under [tree].
FlatTree flattenTree(Repository git, ObjectId? tree) {
  final out = <String, FlatEntry>{};
  if (tree == null) return out;
  void walk(ObjectId id, String prefix) {
    for (final entry in git.objects.readTyped<Tree>(id).entries) {
      final path = '$prefix${entry.name}';
      if (entry.mode.isTree) {
        walk(entry.id, '$path/');
      } else {
        out[pathKey(path)] = FlatEntry(path, entry.mode, entry.id);
      }
    }
  }

  walk(tree, '');
  return out;
}

FlatTree flattenCommit(Repository git, ObjectId? commit) =>
    commit == null ? {} : flattenTree(git, git.objects.readTyped<Commit>(commit).tree);

/// Writes the trees for [files] and returns the root tree id. A path that is a file on one
/// side and a folder on the other keeps the folder; the file gets " (file)".
ObjectId writeFlatTree(Repository git, FlatTree files) {
  final root = _Node();
  final sorted = files.values.toList()..sort((a, b) => a.path.compareTo(b.path));
  for (final entry in sorted) {
    final parts = entry.path.split('/');
    var node = root;
    for (final part in parts.take(parts.length - 1)) {
      node = node.folders.putIfAbsent(part, _Node.new);
    }
    node.files[parts.last] = entry;
  }

  ObjectId write(_Node node) {
    final entries = <TreeEntry>[
      for (final MapEntry(key: name, value: child) in node.folders.entries)
        TreeEntry.named(mode: FileMode.directory, name: name, id: write(child)),
      for (final MapEntry(key: name, value: file) in node.files.entries)
        TreeEntry.named(
            mode: file.mode, name: node.folders.containsKey(name) ? '$name (file)' : name, id: file.id),
    ];
    return git.objects.write(Tree.build(entries));
  }

  return write(root);
}

final class _Node {
  final files = <String, FlatEntry>{};
  final folders = <String, _Node>{};
}

/// The entry at [path] in [tree], walking only the folders on the way (names compared NFC).
TreeEntry? entryAt(Repository git, ObjectId tree, String path) {
  var current = tree;
  final parts = path.split('/');
  for (var i = 0; i < parts.length; i++) {
    final key = pathKey(parts[i]);
    TreeEntry? found;
    for (final entry in git.objects.readTyped<Tree>(current).entries) {
      if (pathKey(entry.name) == key) {
        found = entry;
        break;
      }
    }
    if (found == null) return null;
    if (i == parts.length - 1) return found;
    if (!found.mode.isTree) return null;
    current = found.id;
  }
  return null;
}

typedef PathChange = ({String path, TreeEntry? before, TreeEntry? after});

/// Paths whose entries differ between two trees, skipping identical subtrees.
List<PathChange> changedPaths(Repository git, ObjectId? before, ObjectId? after, [String prefix = '']) {
  if (before == after) return const [];
  final byName = <String, (TreeEntry?, TreeEntry?)>{};
  for (final e in before == null ? const <TreeEntry>[] : git.objects.readTyped<Tree>(before).entries) {
    byName[e.name] = (e, null);
  }
  for (final e in after == null ? const <TreeEntry>[] : git.objects.readTyped<Tree>(after).entries) {
    byName[e.name] = (byName[e.name]?.$1, e);
  }
  final out = <PathChange>[];
  byName.forEach((name, pair) {
    final (x, y) = pair;
    if (x != null && y != null && x.mode == y.mode && x.id == y.id) return;
    final path = '$prefix$name';
    final xTree = x != null && x.mode.isTree ? x : null, yTree = y != null && y.mode.isTree ? y : null;
    if (xTree != null || yTree != null) out.addAll(changedPaths(git, xTree?.id, yTree?.id, '$path/'));
    final xFile = x != null && !x.mode.isTree ? x : null, yFile = y != null && !y.mode.isTree ? y : null;
    if (xFile?.id != yFile?.id || xFile?.mode != yFile?.mode) out.add((path: path, before: xFile, after: yFile));
  });
  return out;
}

/// Files that differ between two flat trees, by path.
List<GitCheckoutChange> checkoutChanges(FlatTree before, FlatTree after) => [
      for (final MapEntry(:key, :value) in after.entries)
        if (before[key] != value) GitCheckoutChange(value.path, before[key]?.public, value.public),
      for (final MapEntry(:key, :value) in before.entries)
        if (!after.containsKey(key)) GitCheckoutChange(value.path, value.public, null),
    ]..sort((a, b) => a.path.compareTo(b.path));

/// What a commit would change: added/modified/deleted, by path.
List<GitChange> statusChanges(FlatTree before, FlatTree after) {
  final out = <GitChange>[];
  after.forEach((key, entry) {
    final old = before[key];
    if (old == null) {
      out.add(GitChange(entry.path, GitChangeKind.added));
    } else if (old.id != entry.id || old.mode != entry.mode) {
      out.add(GitChange(entry.path, GitChangeKind.modified));
    }
  });
  before.forEach((key, entry) {
    if (!after.containsKey(key)) out.add(GitChange(entry.path, GitChangeKind.deleted));
  });
  return out..sort((a, b) => a.path.compareTo(b.path));
}

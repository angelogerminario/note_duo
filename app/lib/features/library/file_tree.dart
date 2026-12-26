import 'package:flutter/foundation.dart' show listEquals;
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

/// One row of the file tree: a vault item and, for a folder, the rows inside it.
final class FileNode {
  const FileNode(this.item, [this.children = const []]);

  final VaultItem item;
  final List<FileNode> children;

  VaultPath get path => item.path;
  bool get isFolder => item.isFolder;

  /// What a folder holds, its folders' files too, counted once.
  ({int notes, int files}) get inside => _inside[this] ??= _count();

  static final _inside = Expando<({int notes, int files})>();

  ({int notes, int files}) _count() {
    var notes = 0, files = 0;
    for (final child in children) {
      if (child.isFolder) {
        notes += child.inside.notes;
        files += child.inside.files;
      } else {
        files++;
        if (child.item.kind == VaultItemKind.note) notes++;
      }
    }
    return (notes: notes, files: files);
  }
}

/// The vault's items as a tree: folders first, then by name (numbers in order, case ignored). With
/// a [filter], only the items whose name contains it (case ignored) and the folders on the way to
/// them.
List<FileNode> buildFileTree(Iterable<VaultItem> items, {String filter = ''}) {
  final query = filter.trim().toLowerCase();
  final byParent = <VaultPath, List<VaultItem>>{};
  for (final item in items) {
    if (item.path.isRoot) continue;
    byParent.putIfAbsent(item.path.parent ?? VaultPath.root, () => []).add(item);
  }
  bool matches(VaultItem item) => query.isEmpty || item.path.name.toLowerCase().contains(query);
  List<FileNode> nodes(VaultPath folder) {
    final children = [...?byParent[folder]]..sort(compareItems);
    final result = <FileNode>[];
    for (final item in children) {
      if (!item.isFolder) {
        if (matches(item)) result.add(FileNode(item));
        continue;
      }
      final inside = nodes(item.path);
      if (query.isEmpty || inside.isNotEmpty || matches(item)) result.add(FileNode(item, inside));
    }
    return result;
  }

  return nodes(VaultPath.root);
}

/// What is right inside [folder] in [roots] (the tree's top level for the vault's root); null
/// when the tree has no such folder.
List<FileNode>? childrenOf(List<FileNode> roots, VaultPath folder) {
  if (folder.isRoot) return roots;
  final parent = folder.parent;
  final siblings = parent == null ? null : childrenOf(roots, parent);
  for (final node in siblings ?? const <FileNode>[]) {
    if (node.isFolder && node.path == folder) return node.children;
  }
  return null;
}

/// Folders first, then by name: numbers in order, case ignored.
int compareItems(VaultItem a, VaultItem b) {
  if (a.isFolder != b.isFolder) return a.isFolder ? -1 : 1;
  final c = naturalCompare(a.path.name.toLowerCase(), b.path.name.toLowerCase());
  return c != 0 ? c : a.path.name.compareTo(b.path.name);
}

/// A row as shown: the node and, from the top level down, its index among its siblings and
/// how many they are (for the indent guides).
typedef TreeRow = ({FileNode node, List<(int, int)> depth});

/// The rows to show: the top level, and what's inside each folder [isExpanded] says is open.
List<TreeRow> visibleRows(List<FileNode> roots, bool Function(VaultPath folder) isExpanded) {
  final rows = <TreeRow>[];
  void walk(List<FileNode> nodes, List<(int, int)> depth) {
    for (var i = 0; i < nodes.length; i++) {
      final node = nodes[i];
      final here = [...depth, (i, nodes.length)];
      rows.add((node: node, depth: here));
      if (node.isFolder && isExpanded(node.path)) walk(node.children, here);
    }
  }

  walk(roots, const []);
  return rows;
}

/// The folders [path] could move into (the Move To list): the vault's root, then every folder
/// by path, without [path] itself and what's inside it.
List<VaultPath> moveTargets(Iterable<VaultItem> items, VaultPath path) => [
  VaultPath.root,
  ...([
    for (final item in items)
      if (item.isFolder && !item.path.isWithin(path)) item.path,
  ]..sort()),
];

/// A tag in the nested tag tree: `area/sub` is `sub` inside `area`.
final class TagNode {
  const TagNode(this.tag, this.name, this.count, this.children);

  /// The whole tag (`area/sub`), as first spelled in the vault.
  final String tag;

  /// Its last part (`sub`).
  final String name;

  /// Notes with exactly this tag; null for a parent only used through its children.
  final int? count;
  final List<TagNode> children;

  @override
  bool operator ==(Object other) =>
      other is TagNode &&
      other.tag == tag &&
      other.name == name &&
      other.count == count &&
      listEquals(other.children, children);

  @override
  int get hashCode => Object.hash(tag, name, count, children.length);
}

/// The vault's tags as a tree: every prefix of a nested tag is a node, case ignored, in name order.
List<TagNode> buildTagTree(Iterable<TagCount> counts) {
  final countOf = <String, int>{};
  final spelling = <String, String>{};
  for (final c in counts) {
    final key = c.tag.toLowerCase();
    countOf[key] = (countOf[key] ?? 0) > c.count ? countOf[key]! : c.count;
    final parts = c.tag.split('/').where((p) => p.isNotEmpty).toList();
    for (var i = 1; i <= parts.length; i++) {
      final prefix = parts.take(i).join('/');
      spelling.putIfAbsent(prefix.toLowerCase(), () => prefix);
    }
  }
  final byParent = <String, List<String>>{};
  for (final key in spelling.keys) {
    final cut = key.lastIndexOf('/');
    byParent.putIfAbsent(cut < 0 ? '' : key.substring(0, cut), () => []).add(key);
  }
  List<TagNode> nodes(String parent) {
    final keys = [...?byParent[parent]]..sort(naturalCompare);
    return [
      for (final key in keys)
        TagNode(spelling[key]!, spelling[key]!.split('/').last, countOf[key], nodes(key)),
    ];
  }

  return nodes('');
}

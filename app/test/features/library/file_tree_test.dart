// The library's models: the file tree's order and filter, the rows shown, the Move To list
// and the tag tree.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/library/file_tree.dart';
import 'package:note_duo/features/library/tags_view.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

VaultItem _item(String path) {
  final p = VaultPath(path);
  return VaultItem(p, p.extension.isEmpty ? VaultItemKind.folder : p.kind, modified: DateTime(2026));
}

List<VaultItem> _items(List<String> paths) => [for (final p in paths) _item(p)];

/// The tree as indented lines (two spaces per level), folders marked with a slash.
List<String> _lines(List<FileNode> nodes, [String indent = '']) => [
  for (final n in nodes) ...[
    '$indent${n.path.name}${n.isFolder ? '/' : ''}',
    ..._lines(n.children, '$indent  '),
  ],
];

void main() {
  final vault = _items([
    'Projects',
    'Projects/Plan.md',
    'Projects/Board.canvas',
    'Projects/archive',
    'Projects/archive/Old plan.md',
    'note 10.md',
    'note 2.md',
    'Alpha.md',
    'attachments',
    'attachments/photo.png',
  ]);

  test('folders first, then names: numbers in order, case ignored', () {
    expect(_lines(buildFileTree(vault)), [
      'attachments/',
      '  photo.png',
      'Projects/',
      '  archive/',
      '    Old plan.md',
      '  Board.canvas',
      '  Plan.md',
      'Alpha.md',
      'note 2.md',
      'note 10.md',
    ]);
  });

  test('a filter keeps matching names and the folders on the way to them', () {
    expect(_lines(buildFileTree(vault, filter: ' PLAN ')), [
      'Projects/',
      '  archive/',
      '    Old plan.md',
      '  Plan.md',
    ]);
    // A matching folder shows even when nothing inside matches.
    expect(_lines(buildFileTree(vault, filter: 'attach')), ['attachments/']);
    expect(buildFileTree(vault, filter: 'nothing'), isEmpty);
  });

  test('rows show what open folders hold, with each level’s place for the guides', () {
    final tree = buildFileTree(vault);
    final closed = visibleRows(tree, (_) => false);
    expect(
      [for (final r in closed) r.node.path.value],
      ['attachments', 'Projects', 'Alpha.md', 'note 2.md', 'note 10.md'],
    );
    final open = visibleRows(tree, (f) => f.value == 'Projects');
    expect([for (final r in open) r.node.path.value].sublist(1, 5), [
      'Projects',
      'Projects/archive',
      'Projects/Board.canvas',
      'Projects/Plan.md',
    ]);
    final plan = open.firstWhere((r) => r.node.path.value == 'Projects/Plan.md');
    expect(plan.depth, [(1, 5), (2, 3)]);
  });

  test('Move To lists the root and every folder but the item itself and what is inside it', () {
    expect(moveTargets(vault, VaultPath('Projects')), [VaultPath.root, VaultPath('attachments')]);
    expect(moveTargets(vault, VaultPath('Alpha.md')), [
      VaultPath.root,
      VaultPath('attachments'),
      VaultPath('Projects'),
      VaultPath('Projects/archive'),
    ]);
  });

  group('tag tree', () {
    String show(List<TagNode> nodes, [String indent = '']) => [
      for (final n in nodes) '$indent${n.name} (${n.count ?? '-'})\n${show(n.children, '$indent  ')}',
    ].join();

    test('nested tags become a tree; parents exist when only children are used', () {
      final tree = buildTagTree(const [
        TagCount('area/work', 3),
        TagCount('area/home', 1),
        TagCount('idea', 2),
        TagCount('area/work/meetings', 1),
      ]);
      expect(show(tree), 'area (-)\n  home (1)\n  work (3)\n    meetings (1)\nidea (2)\n');
      expect(tree.first.children.last.tag, 'area/work');
    });

    test('case is ignored, the first spelling kept, and the larger count wins', () {
      final tree = buildTagTree(const [TagCount('Idea', 2), TagCount('idea', 5)]);
      expect(show(tree), 'Idea (5)\n');
    });

    test('names sort with numbers in order', () {
      final tree = buildTagTree(const [TagCount('q10', 1), TagCount('q2', 1), TagCount('Q1', 1)]);
      expect([for (final n in tree) n.name], ['Q1', 'q2', 'q10']);
    });

    test('the short list: the most used top tags, by name when as used; the open tag too', () {
      final tree = buildTagTree([
        for (var i = 10; i < 30; i++) TagCount('t$i', 1),
        const TagCount('work', 9),
        const TagCount('area', 1),
        const TagCount('area/home', 4),
        const TagCount('area/work', 3),
      ]);
      List<String> short({String? open}) => [for (final n in shortTags(tree, open: open)) n.tag];
      expect(short(), ['work', 'area', for (var i = 10; i < 20; i++) 't$i']);
      expect(short(open: 'work'), short());
      expect(short(open: 'area/home'), [...short(), 'area/home']);
      expect(flatTags(tree), hasLength(24), reason: 'nested ones and their parent');
    });
  });
}

// The sync policy's pieces: addresses, names, messages, merging one file, settings, link
// fixes.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:obsidian_md/obsidian_md.dart' show SourceRange;
import 'package:path/path.dart' as p;
import 'package:sync/src/policy/sync_controller.dart' show applyLinkFixes;
import 'package:sync/sync.dart';
import 'package:test/test.dart';
import 'package:vault/vault.dart';

Uint8List bytes(String s) => Uint8List.fromList(utf8.encode(s));
String text(Uint8List b) => utf8.decode(b);

String canvas(List<(String, double, String)> nodes) => jsonEncode({
      'nodes': [
        for (final (id, x, t) in nodes) {'id': id, 'type': 'text', 'text': t, 'x': x, 'y': 0, 'width': 100, 'height': 50},
      ],
      'edges': <Object>[],
    });

List<Map<String, Object?>> nodesOf(String json) =>
    [for (final n in (jsonDecode(json) as Map<String, Object?>)['nodes']! as List<Object?>) n! as Map<String, Object?>];

void main() {
  const merger = VaultContentMerger();

  test('remote addresses', () {
    expect(GitRemoteAddress.tryParse('https://github.com/me/notes')?.url, 'https://github.com/me/notes');
    expect(GitRemoteAddress.tryParse('github.com/me/notes.git')?.repositoryName, 'notes');
    expect(GitRemoteAddress.tryParse('git@github.com:me/notes.git')?.url, 'https://github.com/me/notes.git');
    expect(GitRemoteAddress.tryParse('https://github.com/me/notes/')?.displayName, 'GitHub › me/notes');
    expect(GitRemoteAddress.tryParse('notes'), isNull);
    expect(GitRemoteAddress.tryParse('https://github.com/me'), isNull);
    // ssh:// and http:// become https; credentials, queries and fragments are dropped.
    expect(GitRemoteAddress.tryParse('ssh://git@gitlab.com/team/notes.git')?.url, 'https://gitlab.com/team/notes.git');
    expect(GitRemoteAddress.tryParse('http://user:pw@Codeberg.org/me/n?x=1#y')?.url, 'https://codeberg.org/me/n');
    expect(GitRemoteAddress.tryParse(' https://example.com:8443/a/b ')?.displayName, 'example.com › a/b');
    expect(GitRemoteAddress.tryParse('https://git hub.com/a/b'), isNull);
  });

  test('two devices with the writing guide keep one of them whole', () {
    final path = WritingGuide.path.value, known = WritingGuide.bytes, other = bytes('# A newer one\n');
    ContentMergeResult merge(Uint8List ours, Uint8List theirs) => merger.merge(path, null, ours, theirs);
    expect((merge(known, other) as ContentMerged).data, other);
    expect((merge(other, known) as ContentMerged).data, other);
    expect((merge(known, known) as ContentMerged).data, known);
    // Two of somebody's own are texts like any other, and so is the guide's text elsewhere.
    expect((merge(bytes('a\n'), bytes('b\n')) as ContentMerged).data, bytes('a\nb\n'));
    expect((merger.merge('Copy.md', null, known, other) as ContentMerged).data, isNot(other));
  });

  test('conflict copy names round trip', () {
    final date = DateTime.fromMillisecondsSinceEpoch(1762871520 * 1000);
    final name = ConflictCopy.name('Folder/Meeting.md', 'iPad', date: date);
    expect(name, startsWith('Folder/Meeting (conflict, iPad, 2025-'));
    expect(name, endsWith(').md'));
    final parsed = ConflictCopy.parse(name);
    expect(parsed?.originalPath, 'Folder/Meeting.md');
    expect(parsed?.device, 'iPad');
    expect(parsed?.date, ConflictCopy.stamp(date));
    expect(ConflictCopy.parse('Folder/Meeting.md'), isNull);
    // Device names can't break the name; no extension; a dotted folder.
    expect(ConflictCopy.parse(ConflictCopy.name('a.b/N', 'My (old) / iPad', date: date))?.device, 'My (old - iPad');
    expect(ConflictCopy.parse(ConflictCopy.name('a.b/N', 'x', date: date))?.originalPath, 'a.b/N');
  });

  test('commit messages name files and the device', () {
    final message = SyncMessages.commit(const [
      GitChange('A.md', GitChangeKind.modified),
      GitChange('x/B.md', GitChangeKind.added),
      GitChange('C.md', GitChangeKind.added),
    ], 'iPhone');
    expect(message, 'iPhone: edited A, B and 1 more\n\nDevice: iPhone');
    expect(SyncMessages.commit(const [GitChange('N.md', GitChangeKind.added)], 'iPad'), 'iPad: added N\n\nDevice: iPad');
    expect(SyncMessages.commit(const [GitChange('a/.gitignore', GitChangeKind.deleted)], 'Mac'),
        'Mac: deleted .gitignore\n\nDevice: Mac');
  });

  test('encrypted commit messages name no files', () {
    expect(SyncMessages.commit(const [GitChange('Diary/Secret.md', GitChangeKind.modified)], 'iPhone', encrypted: true),
        'iPhone: updated notes\n\nDevice: iPhone');
  });

  test('text merges by word; no base is a union', () {
    final r = merger.merge('N.md', bytes('a b c'), bytes('A b c'), bytes('a b C'));
    expect(r, isA<ContentMerged>());
    expect(text((r as ContentMerged).data), 'A b C');
    expect(merger.merge('N.md', bytes('x'), bytes('y'), bytes('z')), isA<ContentConflict>());
    final union = merger.merge('D.md', null, bytes('# Day\nphone\n'), bytes('# Day\nipad\n'));
    expect(text((union as ContentMerged).data), '# Day\nphone\nipad\n');
    // A file without extension merges as text only when both sides are text.
    expect(merger.merge('README', bytes('a b'), bytes('A b'), bytes('a B')), isA<ContentMerged>());
    expect(merger.merge('blob', bytes('a'), Uint8List.fromList([0, 1]), bytes('b')), isA<ContentConflict>());
  });

  test('binary keeps ours as a conflict', () {
    final r = merger.merge('a.png', Uint8List.fromList([1]), Uint8List.fromList([2]), Uint8List.fromList([3]));
    expect((r as ContentConflict).merged, [2]);
    // An old-format ink drawing takes the binary rule.
    expect(merger.merge('Drawing.svg', bytes('<svg/>'), bytes('<svg>o</svg>'), bytes('<svg>t</svg>')),
        isA<ContentConflict>());
  });

  test('canvas merges by card', () {
    final base = canvas([('a', 0, 'one'), ('b', 200, 'two')]);
    final ours = canvas([('a', 50, 'one'), ('b', 200, 'two'), ('c', 400, 'new here')]);
    final theirs = canvas([('a', 0, 'one, edited')]);
    final r = merger.merge('p.canvas', bytes(base), bytes(ours), bytes(theirs));
    final nodes = nodesOf(text((r as ContentMerged).data));
    expect([for (final n in nodes) n['id']], ['a', 'c']);
    expect(nodes[0]['x'], 50);
    expect(nodes[0]['text'], 'one, edited');
    // A side that isn't a canvas keeps ours.
    expect(merger.merge('p.canvas', bytes(base), bytes(ours), bytes('not json')), isA<ContentConflict>());
  });

  test('an open canvas merges by card; both moving one card keeps ours and says so', () {
    final base = canvas([('a', 0, 'one'), ('b', 200, 'two')]);
    final ours = canvas([('a', 50, 'one'), ('b', 200, 'two'), ('c', 400, 'new here')]);
    final theirs = canvas([('a', 0, 'one, edited')]);
    final merged = VaultContentMerger.mergeText('p.canvas', base, ours, theirs)!;
    expect(merged.isClean, isTrue);
    expect([for (final n in nodesOf(merged.text)) n['id']], ['a', 'c']);

    final theirsMoved = canvas([('a', 900, 'one, edited'), ('c', 400, 'new here')]);
    final oursMoved = canvas([('a', 300, 'one, edited'), ('c', 400, 'new here')]);
    final clash = VaultContentMerger.mergeText('p.canvas', merged.text, oursMoved, theirsMoved)!;
    expect(clash.isClean, isFalse);
    expect(nodesOf(clash.text)[0]['x'], 300);
  });

  test('card text edited on both sides: merged by word, overlaps are a conflict', () {
    final base = canvas([('a', 0, 'one two three')]);
    final clean = VaultContentMerger.mergeText(
        'p.canvas', base, canvas([('a', 0, 'ONE two three')]), canvas([('a', 0, 'one two THREE')]))!;
    expect(clean.isClean, isTrue);
    expect(nodesOf(clean.text)[0]['text'], 'ONE two THREE');
    // Theirs goes to the conflict copy.
    final clash =
        VaultContentMerger.mergeText('p.canvas', base, canvas([('a', 0, 'uno two three')]), canvas([('a', 0, 'eins two three')]))!;
    expect(clash.isClean, isFalse);
    expect(nodesOf(clash.text)[0]['text'], 'uno two three');
  });

  test("flashcards' records merge card by card, the one answered last winning", () {
    String deck(String answers, String at) =>
        '{"version": 1, "decks": {"D.md": {"Q": {"answers": "$answers", "at": "$at"}}}}';
    final r = merger.merge(
      '.noteduo/flashcards.json',
      null,
      bytes(deck('w', '2026-12-17T10:00:00.000Z')),
      bytes(deck('wr', '2026-12-17T11:00:00.000Z')),
    );
    final json = jsonDecode(text((r as ContentMerged).data)) as Map<String, Object?>;
    expect(json['decks'], {
      'D.md': {
        'Q': {'answers': 'wr', 'at': '2026-12-17T11:00:00.000Z'},
      },
    });
    // A side that isn't JSON: the other's.
    final broken = merger.merge('.noteduo/flashcards.json', null, bytes('{'), bytes(deck('a', '2026-12-17T09:00:00Z')));
    expect(text((broken as ContentMerged).data), contains('"answers" : "a"'));
  });

  test('app settings keep ours', () {
    for (final path in ['.noteduo/pens.json', '.obsidian/app.json']) {
      final r = merger.merge(path, bytes('1'), bytes('2'), bytes('3'));
      expect(text((r as ContentMerged).data), '2');
    }
  });

  group('settings', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('sync-settings-'));
    tearDown(() => dir.deleteSync(recursive: true));

    const settings = GitVaultSettings(
        remoteUrl: 'https://github.com/me/notes',
        branch: 'main',
        authorName: 'Me',
        authorEmail: 'me@example.com',
        deviceName: 'iPhone');

    test('save and load, inside .git', () async {
      expect(await GitVaultSettings.load(dir.path), isNull);
      final changed = settings.copyWith(accountId: 'A1', syncOnCellular: false, encryptionKey: 'abcd');
      await changed.save(dir.path);
      expect(File(p.join(dir.path, '.git', 'noteduo', 'settings.json')).existsSync(), isTrue);
      expect(await GitVaultSettings.load(dir.path), changed);
      expect(changed.copyWith(accountId: null).accountId, isNull);
      expect(changed.copyWith(branch: 'x').encryptionKey, 'abcd');
      expect(GitVaultSettings.isGitVault(dir.path), isFalse); // no repository
      File(p.join(dir.path, '.git', 'HEAD')).writeAsStringSync('ref: refs/heads/main\n');
      expect(GitVaultSettings.isGitVault(dir.path), isTrue);
    });

    test("reads an earlier version's file and writes every key it needs", () {
      const earlier = '{\n  "accountID" : "A1",\n  "authorEmail" : "me@x",\n  "authorName" : "Me",\n'
          '  "autoSync" : true,\n  "branch" : "main",\n  "checkInterval" : 30,\n  "commitDelay" : 10,\n'
          '  "deviceName" : "iPhone",\n  "remoteURL" : "https:\\/\\/github.com\\/me\\/notes",\n'
          '  "syncOnCellular" : false\n}';
      final read = GitVaultSettings.fromJson(jsonDecode(earlier))!;
      expect(read.remoteUrl, 'https://github.com/me/notes');
      expect(read.accountId, 'A1');
      expect(read.syncOnCellular, isFalse);
      expect(read.encryptionKey, isNull);
      expect(settings.toJson().keys, containsAll(['autoSync', 'checkInterval', 'commitDelay', 'syncOnCellular']));
      expect(GitVaultSettings.fromJson({'branch': 'main'}), isNull);
    });
  });

  test('link fixes apply from the end, only where the text is still as indexed', () {
    final path = VaultPath('A.md');
    LinkFix fix(int start, int end, String to, [String? expected]) =>
        LinkFix(path: path, range: SourceRange(start, end), replacement: to, expected: expected);
    const source = 'See [[Old]] and [[Old|alias]] and [[Gone]].';
    final (out, count) = applyLinkFixes(source, [
      fix(6, 9, 'New', 'Old'),
      fix(18, 21, 'New', 'Old'),
      fix(36, 40, 'X', 'Old'), // changed since indexing
    ]);
    expect(out, 'See [[New]] and [[New|alias]] and [[Gone]].');
    expect(count, 2);
    // Overlapping edits: the later one wins, the other is skipped.
    expect(applyLinkFixes('abcdef', [fix(1, 4, 'X'), fix(2, 5, 'Y')]), ('abYf', 1));
  });
}

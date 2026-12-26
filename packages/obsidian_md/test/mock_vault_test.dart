// A generated vault (mock_vault.dart): every note, written to disk and read back, splits into
// blocks that join to the same text, byte for byte; every block parses and keeps the
// invariants; metadata finds what the note holds and nothing hidden in code, math or comments.
import 'dart:convert';
import 'dart:io';

import 'package:obsidian_md/mock_vault.dart';
import 'package:obsidian_md/obsidian_md.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support.dart';

void main() {
  final notes = mockVault();

  test('the mock vault is a vault: many notes, every construct, a few long ones', () {
    expect(notes.length, greaterThan(300));
    final all = notes.map((n) => n.text).join('\n');
    for (final construct in [
      '---\ntitle:',
      '> [!',
      '```',
      r'$$',
      '| --- |',
      '%%\n',
      '[^1]: ',
      '<details>',
      '![[',
      '\r\n',
      '📅',
    ]) {
      expect(all, contains(construct), reason: construct);
    }
    expect(notes.map((n) => n.text.length).reduce((a, b) => a > b ? a : b), greaterThan(20000));
  });

  test('every note round trips through a file, byte for byte', () {
    final dir = Directory.systemTemp.createTempSync('mock-vault-');
    addTearDown(() => dir.deleteSync(recursive: true));
    for (final note in notes) {
      final file = File(p.join(dir.path, note.path))..createSync(recursive: true);
      final bytes = utf8.encode(note.text);
      file.writeAsBytesSync(bytes);
      final text = utf8.decode(file.readAsBytesSync());
      final joined = splitBlocks(text).map((b) => b.source).join();
      expect(utf8.encode(joined), bytes, reason: note.path);
    }
  });

  test('every note keeps the invariants; metadata finds what it holds', () {
    var links = 0, tasks = 0;
    for (final note in notes) {
      final meta = checkNote(note.text, note.path);
      final e = note.expected;
      if (!e.exact) continue;
      String why(String what) => '${note.path}: $what';
      expect(
        meta.links.where((l) => l.kind == LinkKind.wikiLink),
        hasLength(e.wikiLinks),
        reason: why('links'),
      );
      expect(meta.links.where((l) => l.kind == LinkKind.embed), hasLength(e.embeds), reason: why('embeds'));
      expect(meta.links.where((l) => l.kind == LinkKind.markdown), isEmpty, reason: why('web links'));
      expect(meta.tasks, hasLength(e.tasks), reason: why('tasks'));
      expect(meta.tasks.where((t) => t.due != null), hasLength(e.dues), reason: why('due dates'));
      expect(meta.headings, hasLength(e.headings), reason: why('headings'));
      expect({for (final t in meta.tags) t.toLowerCase()}, e.tags, reason: why('tags'));
      expect(meta.blockIds, e.blockIds, reason: why('block ids'));
      expect(meta.aliases, e.aliases, reason: why('aliases'));
      links += e.wikiLinks;
      tasks += e.tasks;
    }
    expect(links, greaterThan(500));
    expect(tasks, greaterThan(300));
  });
}

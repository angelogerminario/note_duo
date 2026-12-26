// Indexes a generated vault of [notes] notes in a temp folder and times the main queries.
//
//   dart run benchmark/index_benchmark.dart [notes]        (JIT)
//   dart build cli -t benchmark/index_benchmark.dart       (AOT, with the bundled SQLite)
import 'dart:io';
import 'dart:math';

import 'package:obsidian_md/obsidian_md.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

Future<void> main(List<String> args) async {
  final count = args.isEmpty ? 2000 : int.parse(args.first);
  final dir = Directory.systemTemp.createTempSync('vault_index_bench_');
  try {
    final bytes = _generate(Directory('${dir.path}/vault')..createSync(), count);
    stdout.writeln('$count notes, ${(bytes / 1e6).toStringAsFixed(1)} MB');
    final vault = Vault(IoFileSystem('${dir.path}/vault', flush: false));
    final runner = await IsolateIndexRunner.spawn(databasePath: '${dir.path}/index.sqlite');
    final indexer = VaultIndexer(vault, runner);

    await _time('full scan (isolate, file db)', indexer.scan);
    await _time('rescan, nothing changed', indexer.scan);
    await _time('search "project alpha"', () => runner.search('project alpha'));
    await _time('search tag:area/design phone', () => runner.search('tag:area/design phone'));
    await _time('backlinks of Note 1', () => runner.backlinks(VaultPath('Folder 1/Note 1.md')));
    await _time('unlinked mentions of Note 1', () => runner.unlinkedMentions(VaultPath('Folder 1/Note 1.md')));
    await _time('rename plan of Note 1', () => runner.renamePlan(VaultPath('Folder 1/Note 1.md'), VaultPath('X.md')));
    await _time('quick switcher "nt 12"', () => runner.quickSwitcher('nt 12'));
    await _time('all tags', runner.allTags);
    await _time('open tasks', runner.tasks);
    await _time('reindex one note', () => indexer.reindex(VaultPath('Folder 2/Note 2.md')));
    await vault.close();
    await runner.close();

    // The scan's parts, in this isolate.
    final notes = <(VaultPath, DateTime, String)>[];
    await _time('  read every note through Vault', () async {
      for (final item in await vault.allItems()) {
        if (item.kind == VaultItemKind.note) notes.add((item.path, item.modified, await vault.readText(item.path)));
      }
      return notes;
    });
    await _time('  extractMetadata of every note', () async => [for (final n in notes) extractMetadata(n.$3)]);
    final index = NoteIndex.open('${dir.path}/phases.sqlite');
    await _time('  NoteIndex.indexNotes (parse + write)', () async {
      for (var i = 0; i < notes.length; i += VaultIndexer.batchSize) {
        index.indexNotes(notes.sublist(i, min(i + VaultIndexer.batchSize, notes.length)));
      }
      return null;
    });
    index.close();
  } finally {
    dir.deleteSync(recursive: true);
  }
}

Future<void> _time(String label, Future<Object?> Function() body) async {
  final sw = Stopwatch()..start();
  final result = await body();
  final size = result is List ? ' (${result.length})' : '';
  stdout.writeln('${label.padRight(36)} ${(sw.elapsedMicroseconds / 1000).toStringAsFixed(1).padLeft(8)} ms$size');
}

const _words = [
  'phone', 'notebook', 'project', 'alpha', 'design', 'folding', 'spread', 'review', 'meeting', 'idea',
  'draft', 'garden', 'travel', 'recipe', 'pencil', 'canvas', 'sync', 'index', 'search', 'link',
];

int _generate(Directory root, int count) {
  final random = Random(42);
  String words(int n) => [for (var i = 0; i < n; i++) _words[random.nextInt(_words.length)]].join(' ');
  var bytes = 0;
  for (var i = 0; i < count; i++) {
    final folder = Directory('${root.path}/Folder ${i % 40}')..createSync(recursive: true);
    final b = StringBuffer()
      ..writeln('---')
      ..writeln('tags: [area/${_words[i % 7]}, status/${i % 3 == 0 ? 'open' : 'done'}]')
      ..writeln('aliases: [NT $i]')
      ..writeln('---')
      ..writeln('# Note $i')
      ..writeln();
    for (var para = 0; para < 12; para++) {
      final target = random.nextInt(count);
      b
        ..writeln('${words(18)} [[Note $target]] ${words(6)} #topic/${_words[para]}.')
        ..writeln()
        ..writeln('- [ ] ${words(5)} 📅 2026-12-${(para % 28 + 1).toString().padLeft(2, '0')}')
        ..writeln('- ${words(8)} mentions Note ${random.nextInt(count)} in passing')
        ..writeln();
    }
    final text = b.toString();
    bytes += text.length;
    File('${folder.path}/Note $i.md').writeAsStringSync(text);
  }
  return bytes;
}

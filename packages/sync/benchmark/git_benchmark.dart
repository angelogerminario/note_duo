// GitDartBackend timing, AOT (in packages/sync):
//   mkdir -p build && dart compile exe benchmark/git_benchmark.dart -o build/git_bench && build/git_bench [notes]
// A synthetic encrypted vault synced between two "phones" over `git http-backend`. Generated data only, never a real vault.
// ignore_for_file: avoid_print
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:git_crypt/git_crypt.dart';
import 'package:path/path.dart' as p;
import 'package:sync/sync.dart';
import 'package:sync/testing.dart';

final _watch = Stopwatch();
const _engine = GitDartEngine();
const _author = GitAuthor('Bench', 'bench@example.com');

Future<T> timed<T>(String what, Future<T> Function() body) async {
  _watch
    ..reset()
    ..start();
  final out = await body();
  print('${what.padRight(48)} ${_watch.elapsedMilliseconds.toString().padLeft(7)} ms  rss ${ProcessInfo.currentRss >> 20} max ${ProcessInfo.maxRss >> 20}');
  return out;
}

String run(List<String> args, String cwd) {
  final r = Process.runSync('git', args,
      workingDirectory: cwd, environment: {...Platform.environment, 'GIT_CONFIG_NOSYSTEM': '1', 'HOME': cwd});
  if (r.exitCode != 0) throw StateError('git $args: ${r.stderr}');
  return (r.stdout as String).trim();
}

Future<void> main(List<String> args) async {
  final notes = args.isEmpty ? 3000 : int.parse(args.first);
  final scratch = Directory.systemTemp.createTempSync('sync-bench-').resolveSymbolicLinksSync();
  final server = await GitHttpServer.start(scratch);
  try {
    await _synthetic(scratch, server, notes);
  } finally {
    await server.close();
    Directory(scratch).deleteSync(recursive: true);
  }
  print('max RSS: ${(ProcessInfo.maxRss / (1 << 20)).round()} MB');
}

final class _KeepOurs implements GitContentMerger {
  @override
  ContentMergeResult merge(String path, Uint8List? base, Uint8List ours, Uint8List theirs) => ContentConflict(ours);
}

Future<void> _synthetic(String scratch, GitHttpServer server, int notes) async {
  final random = Random(7);
  final words = [
    for (var i = 0; i < 2000; i++) String.fromCharCodes([for (var j = 0; j < 3 + random.nextInt(8); j++) 97 + random.nextInt(26)]),
  ];
  String note() => [
        for (var l = 0; l < 25; l++) [for (var w = 0; w < 10; w++) words[random.nextInt(words.length)]].join(' '),
      ].join('\n');

  run(['init', '--bare', '-b', 'main', 'remote.git'], scratch);
  final filter = GitCryptFilter(GitCryptKey.generate());
  final url = server.url('remote.git');
  final a = p.join(scratch, 'a');
  var bytes = 0;
  await timed('generate $notes notes + 20 × 300 KB attachments', () async {
    for (var i = 0; i < notes; i++) {
      final text = note();
      bytes += text.length;
      File(p.join(a, 'Folder ${i % 30}', 'Note $i.md'))
        ..createSync(recursive: true)
        ..writeAsStringSync(text);
    }
    for (var i = 0; i < 20; i++) {
      final data = Uint8List.fromList([for (var j = 0; j < 300 << 10; j++) random.nextInt(256)]);
      bytes += data.length;
      File(p.join(a, 'Attachments', 'img $i.png'))
        ..createSync(recursive: true)
        ..writeAsBytesSync(data);
    }
    File(p.join(a, '.gitattributes')).writeAsStringSync(GitCryptFilter.attributesAdding(null));
  });
  print('  vault size: ${(bytes / (1 << 20)).toStringAsFixed(1)} MB');

  final repoA = await _engine.create(a);
  await repoA.setFilter(filter);
  await repoA.setRemote(url, branch: 'main');
  await timed('A: first commit (scan, encrypt, hash, write)', () => repoA.commitWorkTree('first', _author));
  await timed('A: status, nothing changed', repoA.status);
  await timed('A: first push (pack + deltas, HTTP)', repoA.push);

  final b = p.join(scratch, 'b');
  final repoB = await timed('B: clone (fetch, decrypt, checkout)', () => _engine.clone(b, url: url, filter: filter));
  await timed('B: status after clone', repoB.status);

  void edit(String root, List<int> which, String tag) {
    for (final i in which) {
      final f = File(p.join(root, 'Folder ${i % 30}', 'Note $i.md'));
      final lines = f.readAsStringSync().split('\n');
      lines[i % 20] = '$tag edit';
      f.writeAsStringSync(lines.join('\n'));
    }
  }

  edit(a, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10], 'A');
  await timed('A: status, 10 notes edited', repoA.status);
  await timed('A: not uploaded, 10 notes edited', repoA.notUploaded);
  await timed('A: commit 10 edits', () => repoA.commitWorkTree('ten', _author));
  await timed('A: not uploaded, 10 edits committed', repoA.notUploaded);
  await timed('A: push 10 edits', repoA.push);
  edit(b, [100, 101, 102, 103, 104], 'B');
  await repoB.commitWorkTree('five', _author);
  final remote = await timed('B: fetch 10 edits', repoB.fetch);
  final pending = await timed('B: prepare merge (3-way, decrypt)', () => repoB.prepareMerge(remote!,
      merger: _KeepOurs(), copyName: (path) => '$path conflict', author: _author, message: 'merge'));
  await timed('B: complete checkout', () => repoB.completeCheckout(pending!, merger: _KeepOurs(), copyName: (path) => path));
  await timed('B: push merge', repoB.push);
  await timed('A: fetch + fast-forward', () async {
    final ff = await repoA.prepareMerge((await repoA.fetch())!,
        merger: _KeepOurs(), copyName: (path) => path, author: _author, message: 'm');
    await repoA.completeCheckout(ff!, merger: _KeepOurs(), copyName: (path) => path);
  });
  if ((await repoA.status()).isNotEmpty || (await repoB.status()).isNotEmpty) throw StateError('not clean');
  if (await repoA.head() != await repoB.head()) throw StateError('heads differ');
  await timed('A: history of one note', () async => (await repoA.versions('Folder 1/Note 1.md')).length);
  await timed('A: recent commits + deleted files', () async => [await repoA.recentCommits(), await repoA.deletedFiles()]);
}

// A big upload: 45 PDF-like files (59 MB) in one commit, to a server that closes a connection silent for 30
// seconds, as GitHub does.
//   mkdir -p build && dart compile exe benchmark/push_benchmark.dart -o build/push_bench && build/push_bench [MB] [idle seconds]
// Generated files only.
// ignore_for_file: avoid_print
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:sync/sync.dart';
import 'package:sync/testing.dart';

Future<void> main(List<String> args) async {
  final megabytes = args.isEmpty ? 59 : int.parse(args.first);
  final root = Directory.systemTemp.createTempSync('push_bench');
  try {
    Process.runSync('git', ['init', '--bare', '-b', 'main', '${root.path}/notes.git']);
    Process.runSync('git', ['-C', '${root.path}/notes.git', 'config', 'http.receivepack', 'true']);
    final server = await GitHttpServer.start(root.path, idle: Duration(seconds: args.length > 1 ? int.parse(args[1]) : 30));
    final folder = Directory('${root.path}/phone')..createSync();
    final repo = await IsolateGitEngine().create(folder.path, branch: 'main');
    await repo.setRemote(server.url('notes.git'), branch: 'main');
    const me = GitAuthor('Bench', 'bench@example.com');
    File('${folder.path}/Start.md').writeAsStringSync('# Start\n');
    await repo.commitWorkTree('Start', me);
    await repo.push();

    final random = Random(1);
    const count = 45;
    for (var i = 0; i < count; i++) {
      File('${folder.path}/Lecture $i.pdf').writeAsBytesSync(_pdf(random, megabytes * 1000000 ~/ count));
    }
    await repo.commitWorkTree('Lectures', me);
    final before = ProcessInfo.currentRss;
    final watch = Stopwatch()..start();
    int? firstByte;
    Object? error;
    try {
      await repo.push(progress: (p) {
        if (p.phase == GitPhase.uploading) firstByte ??= watch.elapsedMilliseconds;
      });
    } on Object catch (e) {
      error = e;
    }
    print('$megabytes MB in $count files: ${error ?? 'uploaded'} after ${watch.elapsedMilliseconds} ms '
        '(first byte at ${firstByte ?? '-'} ms), memory ${before ~/ 1000000} -> ${ProcessInfo.maxRss ~/ 1000000} MB');
    await repo.close();
    await server.close();
  } finally {
    root.deleteSync(recursive: true);
  }
}

/// Pages of words between compressed streams, as a PDF has them.
Uint8List _pdf(Random random, int size) {
  final out = BytesBuilder();
  while (out.length < size) {
    out.add('<< /Type /Page /Length ${random.nextInt(99999)} >> stream\n'.codeUnits);
    out.add([for (var i = 0; i < 30000; i++) random.nextInt(256)]);
    out.add('\nendstream endobj\n'.codeUnits);
  }
  return out.takeBytes();
}

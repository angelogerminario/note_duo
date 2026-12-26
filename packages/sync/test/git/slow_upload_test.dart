// An upload lasts as long as its bytes move (it was cut off after a minute, however far it was).
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:sync/src/git/git_dart/http_exchange.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';

import 'support/sandbox.dart' show deleteFolder;

void main() {
  const limit = Duration(seconds: 1);
  final body = Uint8List(12 << 20);

  Future<(HttpExchange, Future<Object>, List<GitProgress>)> upload(void Function(HttpRequest) serve) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen(serve);
    final folder = Directory.systemTemp.createTempSync('slow-upload-');
    addTearDown(() => deleteFolder(folder));
    final file = File('${folder.path}/upload.pack')..writeAsBytesSync(body);
    final seen = <GitProgress>[];
    final exchange = HttpExchange(progress: seen.add, timeout: limit);
    final client = ExchangeClient(exchange);
    addTearDown(client.close);
    final url = Uri.parse('http://127.0.0.1:${server.port}/notes.git/git-receive-pack');
    final answer = client
        .upload(
          url: url,
          headers: const {},
          body: UploadBody(Uint8List(0), file),
          onSent: (bytes) => exchange.report(
            () => GitProgress(GitPhase.uploading, completed: bytes, total: body.length),
            matters: bytes == body.length,
          ),
        )
        .then<Object>((r) => r.statusCode, onError: (Object e) => e);
    return (exchange, answer, seen);
  }

  test('a slow one ends well, long after the limit', () async {
    final (_, answer, seen) = await upload((request) async {
      var got = 0, rested = 0;
      await for (final piece in request) {
        got += piece.length;
        if (got ~/ (1 << 20) > rested) {
          rested++;
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
      }
      request.response.write('$got');
      await request.response.close();
    });
    final watch = Stopwatch()..start();
    expect(await answer, 200);
    expect(watch.elapsed, greaterThan(limit));
    expect(seen.last, GitProgress(GitPhase.uploading, completed: body.length, total: body.length));
    expect(seen.length, greaterThan(3), reason: 'told along the way');
  });

  test('one that stops moving fails', () async {
    final (_, answer, seen) = await upload((request) => request.listen((_) {}).pause());
    expect(await answer, isA<GitNetworkError>());
    expect(seen.last.completed, lessThan(body.length));
  });
}

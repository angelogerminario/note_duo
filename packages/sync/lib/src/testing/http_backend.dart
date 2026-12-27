// Test support (package:sync/testing.dart): `git http-backend` (real git's smart HTTP server, the
// protocol GitHub speaks) behind a Dart HttpServer. Optional Basic auth, and canned failures for
// the error tests.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../git/git_types.dart' show GitCredentials;

/// An answer the server gives instead of git's.
typedef Fault = ({int status, Map<String, String> headers, String body});

/// `git http-backend` behind a Dart HttpServer (CGI).
class GitHttpServer {
  GitHttpServer._(this._server, this.root);
  final HttpServer _server;
  final String root;
  GitCredentials? requireAuth;

  /// Answers every request with this while set (and counts as a request).
  Fault? fault;
  final requests = <String>[];

  /// The bytes each request brought, as [requests].
  final received = <int>[];

  /// Asked for every request with a body, after each piece of it: true cuts the connection.
  bool Function(int bytes)? cutWhen;

  /// The next upload is taken, but its answer never gets out.
  bool loseAnswer = false;
  final protocols = <String?>[];

  /// [idle]: a connection silent for this long is closed (GitHub's: 30 seconds).
  static Future<GitHttpServer> start(String root, {Duration idle = const Duration(seconds: 30)}) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.idleTimeout = idle;
    final out = GitHttpServer._(server, root);
    server.listen(out._handle);
    return out;
  }

  String url(String name) => 'http://127.0.0.1:${_server.port}/$name';

  Future<void> close() => _server.close(force: true);

  static Future<void> _hangUp(HttpRequest req) async =>
      (await req.response.detachSocket(writeHeaders: false)).destroy();

  Future<void> _handle(HttpRequest req) async {
    final body = BytesBuilder();
    var cut = false;
    await for (final piece in req) {
      body.add(piece);
      cut = cutWhen?.call(body.length) ?? false;
      if (cut && body.length != req.contentLength) break;
    }
    requests.add('${req.method} ${req.uri}');
    received.add(body.length);
    if (cut) {
      // A body left unread closes the connection. One that had all come in doesn't: the client would
      // wait for an answer until the idle time is over.
      try {
        await _hangUp(req);
      } on Object {
        // Closed already.
      }
      return;
    }
    final bytes = body.takeBytes();
    protocols.add(req.headers.value('git-protocol'));
    if (fault case final f?) {
      req.response.statusCode = f.status;
      f.headers.forEach(req.response.headers.set);
      req.response.write(f.body);
      await req.response.close();
      return;
    }
    final auth = requireAuth;
    final expected = auth == null ? null : 'Basic ${base64.encode(utf8.encode('${auth.username}:${auth.token}'))}';
    if (expected != null && req.headers.value('authorization') != expected) {
      req.response
        ..statusCode = 401
        ..headers.set('WWW-Authenticate', 'Basic realm="test"');
      await req.response.close();
      return;
    }
    final env = <String, String>{
      'PATH': Platform.environment['PATH'] ?? '/usr/bin',
      'HOME': root,
      'GIT_CONFIG_NOSYSTEM': '1',
      'GIT_PROJECT_ROOT': root,
      'GIT_HTTP_EXPORT_ALL': '1',
      'PATH_INFO': req.uri.path,
      'REQUEST_METHOD': req.method,
      'QUERY_STRING': req.uri.query,
      'CONTENT_TYPE': req.headers.value('content-type') ?? '',
      'CONTENT_LENGTH': '${bytes.length}',
      'REMOTE_USER': 'phone',
      'REMOTE_ADDR': '127.0.0.1',
      'GIT_PROTOCOL': ?req.headers.value('git-protocol'),
      'HTTP_CONTENT_ENCODING': ?req.headers.value('content-encoding'),
    };
    final proc = await Process.start('git', ['http-backend'], environment: env);
    proc.stdin.add(bytes);
    await proc.stdin.close();
    final stderrDone = proc.stderr.drain<void>();
    final output = (await proc.stdout.fold<BytesBuilder>(BytesBuilder(), (b, d) => b..add(d)))
        .takeBytes();
    await proc.exitCode;
    await stderrDone;
    if (loseAnswer && req.method == 'POST') {
      loseAnswer = false;
      return _hangUp(req);
    }
    // CGI response: headers, blank line, body.
    var split = _indexOf(output, const [13, 10, 13, 10]);
    var skip = 4;
    if (split < 0) {
      split = _indexOf(output, const [10, 10]);
      skip = 2;
    }
    final head = latin1.decode(output.sublist(0, split < 0 ? 0 : split));
    final res = req.response;
    for (final line in head.split(RegExp(r'\r?\n'))) {
      final colon = line.indexOf(':');
      if (colon < 0) continue;
      final name = line.substring(0, colon).trim(), value = line.substring(colon + 1).trim();
      if (name.toLowerCase() == 'status') {
        res.statusCode = int.parse(value.split(' ').first);
      } else {
        res.headers.set(name, value);
      }
    }
    res.add(split < 0 ? output : output.sublist(split + skip));
    await res.close();
  }
}

int _indexOf(List<int> data, List<int> pattern) {
  outer:
  for (var i = 0; i + pattern.length <= data.length; i++) {
    for (var j = 0; j < pattern.length; j++) {
      if (data[i + j] != pattern[j]) continue outer;
    }
    return i;
  }
  return -1;
}


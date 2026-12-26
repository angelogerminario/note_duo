// How network failures reach the sync loop.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:sync/src/git/git_dart/http_exchange.dart';
import 'package:sync/src/git/git_dart/remote_refs.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';

import 'support/sandbox.dart';

void main() {
  group('statuses', () {
    final now = DateTime.utc(2026, 11, 23, 12);
    String? Function(String) headers(Map<String, String> h) => (name) => h[name];
    GitException status(int code, [Map<String, String> h = const {}]) => statusError(code, headers(h), now: now);

    test('each is an error of its own', () {
      expect(status(401), const GitAuthFailed());
      expect(status(403), const GitForbidden());
      expect(status(403, {'retry-after': '2'}), const GitRateLimited(Duration(seconds: 2)));
      expect(status(404), const GitRepositoryNotFound());
      expect(status(429), const GitRateLimited());
      expect(status(500), const GitServerError(500));
      expect(status(503, {'retry-after': '120'}), const GitRateLimited(Duration(minutes: 2)));
      expect(status(418), const GitServerError(418));
    });

    test('Retry-After as seconds or a date; GitHub rate limit headers', () {
      Duration? retry(Map<String, String> h) => retryAfter(headers(h), now);
      expect(retry({'retry-after': '30'}), const Duration(seconds: 30));
      expect(retry({'retry-after': 'Mon, 23 Nov 2026 12:01:00 GMT'}), const Duration(minutes: 1));
      expect(retry({'retry-after': 'Mon, 23 Nov 2026 11:00:00 GMT'}), Duration.zero);
      final reset = now.add(const Duration(seconds: 90)).millisecondsSinceEpoch ~/ 1000;
      expect(retry({'x-ratelimit-remaining': '0', 'x-ratelimit-reset': '$reset'}), const Duration(seconds: 90));
      expect(retry({'x-ratelimit-remaining': '12', 'x-ratelimit-reset': '$reset'}), isNull);
      expect(retry({'retry-after': 'soon'}), isNull);
      expect(retry({}), isNull);
    });

    test('which failures are transient', () {
      const transient = [GitRateLimited(), GitServerError(502), GitOffline(), GitNetworkError('x'), GitPushRejectedStale(),
        GitUploadInterrupted(GitOffline())];
      const permanent = [
        GitAuthFailed(), GitForbidden(), GitRepositoryNotFound(), GitUnsupportedServer(), GitBranchNotFound('main'),
        GitPushRejected('hook'), GitFileTooBig('a.mov', 2, 1), GitProtocolError('x'), GitNotARepository('/v'), GitFilterUnavailable('git-crypt'),
        GitFilterFailed('a.md', 'wrong key'), GitMissingObject(GitId('0123456789012345678901234567890123456789')),
      ];
      expect(transient.every((e) => e.isTransient), isTrue);
      expect(permanent.any((e) => e.isTransient), isFalse);
    });

    test('connection failures', () {
      // ENETUNREACH, each system's number.
      final unreachable = Platform.isWindows ? 10051 : Platform.isLinux ? 101 : 51;
      expect(networkError(SocketException('x', osError: OSError('Network is unreachable', unreachable))), const GitOffline());
      // Cut by the server, not by the network: taken for "offline", it hid every failed upload.
      expect(networkError(const SocketException('x', osError: OSError('Connection reset by peer', 54))),
          const GitNetworkError('x: Connection reset by peer'));
      expect(networkError(const SocketException('Connection refused', osError: OSError('refused', 61))),
          const GitNetworkError('Connection refused: refused'));
      expect(networkError(const HandshakeException('bad certificate')), const GitNetworkError('bad certificate'));
      expect(networkError(TimeoutException('slow')), const GitNetworkError('timed out'));
      expect(networkError(const GitAuthFailed()), const GitAuthFailed());
    });

    test('a ref advertisement', () {
      List<int> pkt(String s) => [...(s.length + 4).toRadixString(16).padLeft(4, '0').codeUnits, ...s.codeUnits];
      final id = '1' * 40;
      final data = [
        ...pkt('# service=git-upload-pack\n'), ...'0000'.codeUnits,
        ...pkt('$id HEAD\x00multi_ack symref=HEAD:refs/heads/trunk agent=git/2\n'),
        ...pkt('$id refs/heads/trunk\n'), ...pkt('${'2' * 40} refs/tags/v1\n'), ...pkt('${'3' * 40} refs/tags/v1^{}\n'),
        ...'0000'.codeUnits,
      ];
      final refs = parseAdvertisement(Uint8List.fromList(data));
      expect(refs.defaultBranch, 'trunk');
      expect(refs.branches, ['trunk']);
      expect(refs.refs.keys, ['HEAD', 'refs/heads/trunk', 'refs/tags/v1']);
      final empty = parseAdvertisement(Uint8List.fromList([...pkt('${'0' * 40} capabilities^{}\x00agent=x\n'), ...'0000'.codeUnits]));
      expect(empty.refs, isEmpty);
      expect(() => parseAdvertisement(Uint8List.fromList('zz'.codeUnits)), throwsA(isA<GitProtocolError>()));
    });
  });

  group('against a server', () {
    late GitSandbox box;
    setUp(() async => box = await GitSandbox.create());
    tearDown(() => box.cleanup());

    Future<void> cloneFails(GitException expected) async {
      final folder = box.folder('phone');
      await expectLater(engine.clone(folder, url: box.url), throwsA(expected));
      expect(Directory(folder).existsSync(), isFalse);
    }

    test('HTTP failures', () async {
      box.server.fault = (status: 403, headers: const {}, body: 'no');
      await cloneFails(const GitForbidden());
      box.server.fault = (status: 404, headers: const {}, body: 'no');
      await cloneFails(const GitRepositoryNotFound());
      box.server.fault = (status: 429, headers: const {'retry-after': '30'}, body: 'slow down');
      await cloneFails(const GitRateLimited(Duration(seconds: 30)));
      box.server.fault = (status: 503, headers: const {}, body: 'down');
      await cloneFails(const GitServerError(503));
    });

    test('a web page is not a git server', () async {
      box.server.fault = (status: 200, headers: const {'content-type': 'text/html'}, body: '<html>Sign in</html>');
      await cloneFails(const GitUnsupportedServer());
    });

    test('push and fetch report failures too', () async {
      box.macCommit({'A.md': 'a\n'});
      final phone = box.folder('phone');
      final repo = await engine.clone(phone, url: box.url);
      write(phone, 'B.md', 'b\n');
      await repo.commitWorkTree('b', testAuthor);
      box.server.fault = (status: 403, headers: const {}, body: 'read-only token');
      await expectLater(repo.push(), throwsA(const GitForbidden()));
      box.server.fault = (status: 502, headers: const {}, body: 'bad gateway');
      await expectLater(repo.fetch(), throwsA(const GitServerError(502)));
      box.server.fault = null;
      await repo.push();
    });

    test('nobody listening', () async {
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = socket.port;
      await socket.close();
      await expectLater(engine.listRemote('http://127.0.0.1:$port/x.git'),
          throwsA(isA<GitNetworkError>().having((e) => e.isTransient, 'transient', isTrue)));
    });
  });
}

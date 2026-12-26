import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';
import 'package:sync/sync.dart';

// The repositories a GitHub sign-in reaches, from a fake `GET /user/repos` on loopback.

Map<String, Object?> repo(int n, {bool private = false, bool push = true}) => {
  'full_name': 'octo/repo-$n',
  'clone_url': 'https://github.com/octo/repo-$n.git',
  'private': private,
  'pushed_at': '2026-11-2${n % 10}T09:00:00Z',
  'permissions': {'admin': false, 'push': push, 'pull': true},
};

void main() {
  late HttpServer server;
  late List<HttpRequest> requests;
  late int total;
  late int status;

  setUp(() async {
    requests = [];
    total = 0;
    status = 200;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      requests.add(request);
      final page = int.parse(request.uri.queryParameters['page'] ?? '1');
      final from = (page - 1) * 100;
      final count = (total - from).clamp(0, 100);
      request.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode(status == 200 ? [for (var i = 0; i < count; i++) repo(from + i)] : {'message': 'no'}),
        );
      await request.response.close();
    });
    addTearDown(() => server.close(force: true));
  });

  GitHubRepoLister lister() => GitHubRepoLister(api: 'http://127.0.0.1:${server.port}');

  test('lists every page, the token sent as a bearer, the last pushed first', () async {
    total = 230;
    final repos = await lister().list('tok-1');
    expect(repos, hasLength(230));
    expect(requests, hasLength(3));
    expect(requests.first.headers.value('authorization'), 'Bearer tok-1');
    expect(requests.first.headers.value('user-agent'), 'NoteDuo');
    expect(requests.first.uri.queryParameters, {'per_page': '100', 'sort': 'pushed', 'page': '1'});
    expect(repos.first.fullName, 'octo/repo-0');
    expect(repos.first.cloneUrl, 'https://github.com/octo/repo-0.git');
    expect(repos.first.canPush, isTrue);
    expect(repos.first.pushedAt, DateTime.utc(2026, 11, 20, 9));
  });

  test('private and read-only repositories say so; a page of exactly 100 asks for the next', () async {
    expect(GitHubRepo.fromJson(repo(1, private: true, push: false))?.isPrivate, isTrue);
    expect(GitHubRepo.fromJson(repo(1, push: false))?.canPush, isFalse);
    expect(GitHubRepo.fromJson({'name': 'x'}), isNull);
    total = 100;
    expect(await lister().list('t'), hasLength(100));
    expect(requests, hasLength(2));
  });

  test('a refused token, a forbidden one, a server error', () async {
    status = 401;
    await expectLater(lister().list('t'), throwsA(isA<GitAuthFailed>()));
    status = 403;
    await expectLater(lister().list('t'), throwsA(isA<GitForbidden>()));
    status = 502;
    await expectLater(lister().list('t'), throwsA(isA<GitServerError>()));
  });

  test('no server: a network error', () async {
    final closed = GitHubRepoLister(api: 'http://127.0.0.1:${server.port}');
    await server.close(force: true);
    await expectLater(closed.list('t'), throwsA(isA<GitNetworkError>()));
  });

  group('a new repository (internal 1170)', () {
    late HttpServer github;
    late List<(String, Map<String, Object?>)> posted;
    late int answer;
    late Object reply;

    setUp(() async {
      posted = [];
      github = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      github.listen((request) async {
        final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map<String, Object?>;
        posted.add(('${request.method} ${request.uri.path} ${request.headers.value('authorization')}', body));
        request.response
          ..statusCode = answer
          ..headers.contentType = ContentType.json
          ..write(jsonEncode(reply));
        await request.response.close();
      });
      addTearDown(() => github.close(force: true));
    });

    GitHubRepoLister creator() => GitHubRepoLister(api: 'http://127.0.0.1:${github.port}');

    test('POST /user/repos: empty, private unless asked; the repository answered', () async {
      answer = 201;
      reply = {
        ...repo(7, private: true),
        'full_name': 'octo/My-Notes',
        'clone_url': 'https://github.com/octo/My-Notes.git',
      };
      final made = await creator().create('tok-1', name: 'My-Notes');
      expect(posted.single.$1, 'POST /user/repos Bearer tok-1');
      expect(posted.single.$2, containsPair('name', 'My-Notes'));
      expect(posted.single.$2, containsPair('private', true));
      expect(posted.single.$2, containsPair('auto_init', false));
      expect(
        (made.fullName, made.cloneUrl, made.isPrivate),
        ('octo/My-Notes', 'https://github.com/octo/My-Notes.git', true),
      );
      await creator().create('tok-1', name: 'Open', private: false);
      expect(posted.last.$2, containsPair('private', false));
    });

    test('a name GitHub refuses: its reason; a refused token: the usual error', () async {
      answer = 422;
      reply = {
        'message': 'Repository creation failed.',
        'errors': [
          {
            'resource': 'Repository',
            'code': 'custom',
            'field': 'name',
            'message': 'name already exists on this account',
          },
        ],
      };
      await expectLater(
        creator().create('tok-1', name: 'Notes'),
        throwsA(
          isA<GitHubRepoRefused>().having((e) => e.reason, 'reason', 'Name already exists on this account.'),
        ),
      );
      answer = 401;
      reply = {'message': 'Bad credentials'};
      await expectLater(creator().create('tok-1', name: 'Notes'), throwsA(isA<GitAuthFailed>()));
    });

    test('the reason without errors, or no JSON', () {
      expect(refusalReason('{"message": "Validation Failed"}'), 'Validation Failed.');
      expect(refusalReason('<html>'), 'GitHub refused the name.');
    });
  });
}

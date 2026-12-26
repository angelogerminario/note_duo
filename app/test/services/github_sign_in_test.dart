import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';
import 'package:sync/sync.dart';

// Sign in with GitHub (the device flow) against a fake GitHub on loopback, and signed-in
// accounts renewing their tokens.

/// GitHub's two endpoints, answering from scripts.
final class FakeGitHub {
  FakeGitHub._(this._server) {
    _server.listen(_handle);
  }

  static Future<FakeGitHub> start() async =>
      FakeGitHub._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;
  String get web => 'http://127.0.0.1:${_server.port}';

  /// What polls get, in order (then the token).
  final polls = <Map<String, Object?>>[];
  final requests = <(String, Map<String, String>)>[];
  int refreshes = 0;

  Future<void> close() => _server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final form = Uri.splitQueryString(await utf8.decoder.bind(request).join());
    requests.add((request.uri.path, form));
    // A poll that finds no network: the connection cut before an answer.
    if (request.uri.path == '/login/oauth/access_token' && polls.firstOrNull?['cut'] == true) {
      polls.removeAt(0);
      (await request.response.detachSocket(writeHeaders: false)).destroy();
      return;
    }
    // One that never gets its answer.
    if (request.uri.path == '/login/oauth/access_token' && polls.firstOrNull?['silent'] == true) {
      polls.removeAt(0);
      return;
    }
    final Map<String, Object?> json = switch ((request.uri.path, form['grant_type'])) {
      ('/login/device/code', _) => {
        'device_code': 'dev-1',
        'user_code': 'WDJB-MJHT',
        'verification_uri': 'https://github.com/login/device',
        'expires_in': 900,
        'interval': 5,
      },
      ('/login/oauth/access_token', 'refresh_token') => _refresh(form['refresh_token']),
      ('/login/oauth/access_token', _) when polls.isNotEmpty => polls.removeAt(0),
      ('/login/oauth/access_token', _) => _tokens('a1', 'r1'),
      _ => {'error': 'not_found'},
    };
    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode(json));
    await request.response.close();
  }

  Map<String, Object?> _refresh(String? token) {
    refreshes++;
    return token == 'r1' ? _tokens('a2', 'r2') : {'error': 'bad_refresh_token'};
  }

  static Map<String, Object?> _tokens(String access, String refresh) => {
    'access_token': access,
    'expires_in': 28800,
    'refresh_token': refresh,
    'refresh_token_expires_in': 15897600,
    'token_type': 'bearer',
    'scope': '',
  };
}

void main() {
  late FakeGitHub github;
  late List<Duration> waits;
  late DateTime now;
  late GitHubDeviceFlow flow;

  setUp(() async {
    github = await FakeGitHub.start();
    addTearDown(github.close);
    waits = [];
    now = DateTime.utc(2026, 11, 24, 9);
    flow = GitHubDeviceFlow(
      GitHubApp(clientId: 'Iv23test', web: github.web),
      wait: (d) async => waits.add(d),
      now: () => now,
    );
  });

  test('a code to type on GitHub, polled until approved; slow_down slows it', () async {
    github.polls.addAll([
      {'error': 'authorization_pending'},
      {'error': 'slow_down'},
      {'error': 'authorization_pending'},
    ]);
    final code = await flow.start();
    expect(
      (code.userCode, code.verificationUri.host, code.interval),
      ('WDJB-MJHT', 'github.com', const Duration(seconds: 5)),
    );
    expect(github.requests.first.$2, {'client_id': 'Iv23test', 'scope': 'repo'});

    final tokens = (await flow.poll(code))!;
    expect(waits, const [
      Duration(seconds: 5),
      Duration(seconds: 5),
      Duration(seconds: 10),
      Duration(seconds: 10),
    ]);
    expect(github.requests.last.$2, {
      'client_id': 'Iv23test',
      'device_code': 'dev-1',
      'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
    });
    expect((tokens.access, tokens.refresh), ('a1', 'r1'));
    expect(tokens.accessExpires, now.add(const Duration(hours: 8)));
    expect(tokens.refreshExpires, now.add(const Duration(seconds: 15897600)));
    expect(OAuthTokens.decode(tokens.encode())?.encode(), tokens.encode());
  });

  test('GitHub out of reach for a few polls (a phone cutting a hidden app off): asked again', () async {
    github.polls.addAll([
      {'cut': true},
      {'cut': true},
      {'error': 'authorization_pending'},
    ]);
    final code = await flow.start();
    expect((await flow.poll(code))!.access, 'a1');
    expect(waits, hasLength(4));
  });

  test('a poll that never gets an answer (the app was behind the browser): asked again', () async {
    github.polls.add({'silent': true});
    final patient = GitHubDeviceFlow(
      flow.app,
      wait: (_) async {},
      answerWithin: const Duration(milliseconds: 200),
    );
    expect((await patient.poll(await patient.start()))?.access, 'a1');
  });

  test('out of time while GitHub is out of reach: that is what is said', () async {
    github.polls.addAll([
      for (var i = 0; i < 3; i++) {'cut': true},
    ]);
    final code = await flow.start();
    var polled = 0;
    flow = GitHubDeviceFlow(
      GitHubApp(clientId: 'Iv23test', web: github.web),
      wait: (d) async {
        if (++polled == 3) now = now.add(const Duration(hours: 1));
      },
      now: () => now,
    );
    await expectLater(flow.poll(code), throwsA(isA<GitNetworkError>()));
  });

  test('denied, out of time, not set up on GitHub, cancelled', () async {
    final code = await flow.start();
    github.polls.add({'error': 'access_denied', 'error_description': 'The user has denied your app.'});
    await expectLater(
      flow.poll(code),
      throwsA(isA<GitHubSignInError>().having((e) => e.problem, 'problem', SignInProblem.denied)),
    );
    github.polls.add({'error': 'device_flow_disabled'});
    await expectLater(
      flow.poll(code),
      throwsA(isA<GitHubSignInError>().having((e) => e.problem, 'problem', SignInProblem.notSetUp)),
    );
    final asked = github.requests.length;
    expect(await flow.poll(code, cancelled: () => true), isNull);
    now = now.add(const Duration(minutes: 16));
    await expectLater(
      flow.poll(code),
      throwsA(isA<GitHubSignInError>().having((e) => e.problem, 'problem', SignInProblem.expired)),
    );
    expect(github.requests.length, asked, reason: 'neither asked GitHub');
  });

  test('a signed-in account renews its tokens once, before they end', () async {
    final keychain = MemoryTokenStore();
    final accounts = GitAccountStore.memory(keychain, flow.refresh, () => now);
    final account = await accounts.saveSignedIn(
      host: 'github.com',
      login: 'octo',
      tokens: (await flow.poll(await flow.start()))!,
    );
    expect((account.oauth, account.displayName), (true, 'octo · github.com'));
    expect(account.tokenExpires, now.add(const Duration(seconds: 15897600)), reason: 'sign in again then');
    var credentials = (await accounts.credentials(account.id))!;
    expect((credentials.username, credentials.token, github.refreshes), ('x-access-token', 'a1', 0));

    now = now.add(const Duration(hours: 7, minutes: 58)); // ends within 5 minutes
    final both = await Future.wait([accounts.credentials(account.id), accounts.credentials(account.id)]);
    expect([for (final c in both) c!.token], ['a2', 'a2']);
    expect(github.refreshes, 1, reason: 'a refresh token works once');
    expect(OAuthTokens.decode(keychain.tokens[account.id])?.refresh, 'r2');

    // Signing in again keeps the account.
    final again = await accounts.saveSignedIn(
      host: 'github.com',
      login: 'octo',
      tokens: const OAuthTokens(access: 'a9'),
    );
    expect((again.id, accounts.accounts.length), (account.id, 1));
    credentials = (await accounts.credentials(account.id))!;
    expect(credentials.token, 'a9');
  });

  test('a refused renewal: sign in again (the account is marked)', () async {
    final keychain = MemoryTokenStore();
    final accounts = GitAccountStore.memory(keychain, flow.refresh, () => now);
    final account = await accounts.saveSignedIn(
      host: 'github.com',
      login: 'octo',
      tokens: OAuthTokens(access: 'a1', accessExpires: now, refresh: 'revoked'),
    );
    await expectLater(accounts.credentials(account.id), throwsA(isA<GitAuthFailed>()));
    expect(accounts.account(account.id)!.lastFailure, isNotNull);
    expect(accounts.forHost('github.com').single.toJson()['oauth'], isTrue);
    expect(GitAccount.fromJson(accounts.account(account.id)!.toJson())!.oauth, isTrue);
  });

  test('the app is set up only with a client id; its install page', () {
    expect(const GitHubApp(clientId: '').isConfigured, isFalse);
    const app = GitHubApp(clientId: 'Iv23x', page: 'https://github.com/apps/note-duo');
    expect(
      (app.isConfigured, app.installPage.toString()),
      (true, 'https://github.com/apps/note-duo/installations/new'),
    );
  });
}

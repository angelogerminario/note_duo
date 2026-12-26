import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sync/sync.dart';

import '../../platform/json_fields.dart';

/// The app Note Duo signs in to GitHub with: an OAuth App (`Ov…`, internal 138: every
/// repository the account reaches) or a GitHub App (`Iv…`, internal 132: those it's installed
/// on). Its client id is public (it ships in the app; the device flow needs no secret). Empty
/// until it is registered: no "Sign in with GitHub" then.
const gitHubAppClientId = 'Ov23lirNeH6EBq0rKSvn';

/// A GitHub App's page (`https://github.com/apps/<name>`), where it is installed on
/// repositories; empty for an OAuth App.
const gitHubAppPage = '';

/// Where the sign-in talks to: GitHub, or a fake one in tests.
@immutable
final class GitHubApp {
  const GitHubApp({
    required this.clientId,
    this.page = '',
    this.web = 'https://github.com',
    this.api = 'https://api.github.com',
  });

  final String clientId;
  final String page;
  final String web;
  final String api;

  /// The scope an OAuth App asks for: read and write to the account's repositories (a GitHub
  /// App ignores it: its permissions are set where it's registered).
  static const scope = 'repo';

  bool get isConfigured => clientId.isNotEmpty;

  /// Where the app is installed on more repositories.
  Uri? get installPage => page.isEmpty ? null : Uri.parse('$page/installations/new');
}

final gitHubAppProvider = Provider<GitHubApp>(
  (ref) => const GitHubApp(clientId: gitHubAppClientId, page: gitHubAppPage),
);

/// The device flow for the app (tests override it with a fake).
final gitHubSignInProvider = Provider<GitHubDeviceFlow>(
  (ref) => GitHubDeviceFlow(ref.watch(gitHubAppProvider)),
);

/// What the user types on GitHub's page ([verificationUri]) to let the app in.
@immutable
final class DeviceCode {
  const DeviceCode({
    required this.deviceCode,
    required this.userCode,
    required this.verificationUri,
    required this.interval,
    required this.expires,
  });

  final String deviceCode;
  final String userCode;
  final Uri verificationUri;
  final Duration interval;
  final DateTime expires;
}

/// A signed-in account's tokens, kept as one Keychain item (JSON): the access token git uses
/// (8 hours) and the refresh token that renews it (6 months; each renewal replaces both).
@immutable
final class OAuthTokens {
  const OAuthTokens({required this.access, this.accessExpires, this.refresh, this.refreshExpires});

  final String access;
  final DateTime? accessExpires;
  final String? refresh;
  final DateTime? refreshExpires;

  /// Whether to renew it before use: it ends within [margin] and can be renewed.
  bool isStale(DateTime now, {Duration margin = const Duration(minutes: 5)}) =>
      refresh != null && accessExpires != null && !now.add(margin).isBefore(accessExpires!);

  /// From GitHub's token response, received at [now].
  static OAuthTokens? fromResponse(Map<String, Object?> json, DateTime now) {
    final access = json['access_token'];
    if (access is! String || access.isEmpty) return null;
    DateTime? after(Object? seconds) => seconds is int ? now.add(Duration(seconds: seconds)) : null;
    final refresh = json['refresh_token'];
    return OAuthTokens(
      access: access,
      accessExpires: after(json['expires_in']),
      refresh: refresh is String && refresh.isNotEmpty ? refresh : null,
      refreshExpires: after(json['refresh_token_expires_in']),
    );
  }

  String encode() => jsonEncode({
    'access': access,
    'accessExpires': ?accessExpires?.toUtc().toIso8601String(),
    'refresh': ?refresh,
    'refreshExpires': ?refreshExpires?.toUtc().toIso8601String(),
  });

  /// Null when [text] isn't tokens (a damaged item).
  static OAuthTokens? decode(String? text) {
    if (text == null) return null;
    try {
      final json = jsonDecode(text);
      if (json is! Map) return null;
      final access = json.string('access');
      if (access == null) return null;
      return OAuthTokens(
        access: access,
        accessExpires: json.date('accessExpires'),
        refresh: json.string('refresh'),
        refreshExpires: json.date('refreshExpires'),
      );
    } on FormatException {
      return null;
    }
  }
}

enum SignInProblem {
  /// The user said no on GitHub.
  denied,

  /// The code ran out (15 minutes) before it was approved.
  expired,

  /// The app on GitHub has the device flow turned off, or the client id is wrong.
  notSetUp,

  other,
}

/// A sign-in that didn't work; network failures are [GitException]s.
final class GitHubSignInError implements Exception {
  const GitHubSignInError(this.problem, [this.detail]);

  final SignInProblem problem;
  final String? detail;

  @override
  String toString() => 'GitHubSignInError(${problem.name}${detail == null ? '' : ': $detail'})';
}

/// GitHub's device flow (RFC 8628 as GitHub has it): a code for the user to approve on
/// github.com, polled until they do, and the renewal of expiring tokens. No client secret:
/// device-flow tokens renew without one.
class GitHubDeviceFlow {
  GitHubDeviceFlow(
    this.app, {
    Future<void> Function(Duration)? wait,
    DateTime Function()? now,
    this.answerWithin = const Duration(seconds: 20),
  }) : wait = wait ?? Future<void>.delayed,
       now = now ?? DateTime.now;

  final GitHubApp app;

  /// Between two polls (tests skip the wait).
  final Future<void> Function(Duration) wait;
  final DateTime Function() now;

  /// How long a request may take: one a phone cut while the browser was in front never ends by itself.
  final Duration answerWithin;

  static const _deviceGrant = 'urn:ietf:params:oauth:grant-type:device_code';

  Future<DeviceCode> start() async {
    final json = await _post('/login/device/code', {'client_id': app.clientId, 'scope': GitHubApp.scope});
    _check(json);
    final device = json['device_code'], user = json['user_code'], uri = json['verification_uri'];
    if (device is! String || user is! String || uri is! String) {
      throw const GitHubSignInError(SignInProblem.other, 'GitHub sent no code');
    }
    final interval = json['interval'], expires = json['expires_in'];
    return DeviceCode(
      deviceCode: device,
      userCode: user,
      verificationUri: Uri.parse(uri),
      interval: Duration(seconds: interval is int ? interval : 5),
      expires: now().add(Duration(seconds: expires is int ? expires : 900)),
    );
  }

  /// Asks every [DeviceCode.interval] until the user approves (the tokens) or [cancelled]
  /// says to stop (null). GitHub out of reach for a poll is asked again at the next: the browser
  /// covers the app, and a phone may cut a hidden app's network meanwhile ("failed host lookup").
  /// Out of time while it is, that is what is said.
  Future<OAuthTokens?> poll(DeviceCode code, {bool Function()? cancelled}) async {
    var interval = code.interval;
    GitNetworkError? unreached;
    while (true) {
      await wait(interval);
      if (cancelled?.call() ?? false) return null;
      if (!now().isBefore(code.expires)) throw unreached ?? const GitHubSignInError(SignInProblem.expired);
      final Map<String, Object?> json;
      try {
        json = await _post('/login/oauth/access_token', {
          'client_id': app.clientId,
          'device_code': code.deviceCode,
          'grant_type': _deviceGrant,
        });
        unreached = null;
      } on GitNetworkError catch (e) {
        unreached = e;
        continue;
      }
      switch (json['error']) {
        case 'authorization_pending':
          continue;
        case 'slow_down':
          final next = json['interval'];
          interval = next is int ? Duration(seconds: next) : interval + const Duration(seconds: 5);
          continue;
        case null:
          return OAuthTokens.fromResponse(json, now()) ??
              (throw const GitHubSignInError(SignInProblem.other, 'GitHub sent no token'));
        default:
          _check(json);
      }
    }
  }

  /// New tokens for [refreshToken] (it stops working). A refused one throws [GitAuthFailed]:
  /// the account signs in again.
  Future<OAuthTokens> refresh(String refreshToken) async {
    final json = await _post('/login/oauth/access_token', {
      'client_id': app.clientId,
      'grant_type': 'refresh_token',
      'refresh_token': refreshToken,
    });
    if (json['error'] == 'bad_refresh_token') throw const GitAuthFailed();
    _check(json);
    return OAuthTokens.fromResponse(json, now()) ?? (throw const GitAuthFailed());
  }

  void _check(Map<String, Object?> json) {
    final error = json['error'];
    if (error is! String) return;
    final detail = json.string('error_description') ?? error;
    throw GitHubSignInError(switch (error) {
      'access_denied' => SignInProblem.denied,
      'expired_token' || 'token_expired' => SignInProblem.expired,
      'device_flow_disabled' ||
      'incorrect_client_credentials' ||
      'unauthorized_client' => SignInProblem.notSetUp,
      _ => SignInProblem.other,
    }, detail);
  }

  /// GitHub answers these with 200 and an `error` field; JSON when asked for it.
  Future<Map<String, Object?>> _post(String path, Map<String, String> form) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      return await _answer(client, path, form).timeout(answerWithin);
    } on TimeoutException {
      throw GitNetworkError('No answer from ${Uri.parse(app.web).host}');
    } on SocketException catch (e) {
      throw GitNetworkError(e.message);
    } on HandshakeException catch (e) {
      throw GitNetworkError(e.message);
    } on HttpException catch (e) {
      // The connection cut halfway (a phone between networks).
      throw GitNetworkError(e.message);
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, Object?>> _answer(HttpClient client, String path, Map<String, String> form) async {
    final request = await client.postUrl(Uri.parse('${app.web}$path'));
    request.headers
      ..set(HttpHeaders.acceptHeader, 'application/json')
      ..set(HttpHeaders.contentTypeHeader, 'application/x-www-form-urlencoded')
      ..set(HttpHeaders.userAgentHeader, 'NoteDuo');
    request.write(Uri(queryParameters: form).query);
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    Object? json;
    try {
      json = jsonDecode(body);
    } on FormatException {
      json = null;
    }
    if (json is Map<String, Object?>) return json;
    throw GitServerError(response.statusCode);
  }
}

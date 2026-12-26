import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sync/sync.dart';

import 'github_sign_in.dart';

/// A repository an account can reach on GitHub, for the clone form's picker.
@immutable
final class GitHubRepo {
  const GitHubRepo({
    required this.fullName,
    required this.cloneUrl,
    required this.isPrivate,
    required this.canPush,
    this.pushedAt,
  });

  /// "octo/notes".
  final String fullName;
  final String cloneUrl;
  final bool isPrivate;

  /// Whether the account may upload to it (else it can only be cloned read-only).
  final bool canPush;
  final DateTime? pushedAt;

  static GitHubRepo? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final (name, url) = (json['full_name'], json['clone_url']);
    if (name is! String || url is! String) return null;
    final permissions = json['permissions'];
    final pushed = json['pushed_at'];
    return GitHubRepo(
      fullName: name,
      cloneUrl: url,
      isPrivate: json['private'] == true,
      canPush: permissions is Map && permissions['push'] == true,
      pushedAt: pushed is String ? DateTime.tryParse(pushed) : null,
    );
  }

  @override
  bool operator ==(Object other) => other is GitHubRepo && other.cloneUrl == cloneUrl;
  @override
  int get hashCode => cloneUrl.hashCode;
}

/// Lists the repositories a GitHub token reaches (`GET /user/repos`: its own, collaborations
/// and its organizations'; for a GitHub App's sign-in, those the app is installed on), the
/// last pushed first, and creates one on its account. Off the UI isolate (pages of JSON).
class GitHubRepoLister {
  const GitHubRepoLister({this.api = 'https://api.github.com'});

  final String api;

  /// At most [maxPages] of 100. A refused token throws [GitAuthFailed].
  Future<List<GitHubRepo>> list(String token, {int maxPages = 10}) => fetchGitHubRepos(api, token, maxPages);

  /// A new, empty repository [name] on the token's account (`POST /user/repos`, the sign-in's
  /// `repo` scope; internal 1170), private unless [private] is false. A name GitHub refuses
  /// (taken, not allowed) throws [GitHubRepoRefused] with its reason.
  Future<GitHubRepo> create(String token, {required String name, bool private = true}) =>
      createGitHubRepo(api, token, name, private);
}

/// GitHub refused to create a repository: its reason ("Name already exists on this account").
final class GitHubRepoRefused implements Exception {
  const GitHubRepoRefused(this.reason);

  final String reason;

  @override
  String toString() => reason;
}

final gitHubReposProvider = Provider<GitHubRepoLister>(
  (ref) => GitHubRepoLister(api: ref.watch(gitHubAppProvider).api),
);

/// Top-level: the worker's closure captures only these strings.
Future<List<GitHubRepo>> fetchGitHubRepos(String api, String token, int maxPages) =>
    Isolate.run(() => _fetch(api, token, maxPages));

/// Top-level, as [fetchGitHubRepos].
Future<GitHubRepo> createGitHubRepo(String api, String token, String name, bool private) =>
    Isolate.run(() => _create(api, token, name, private));

Future<GitHubRepo> _create(String api, String token, String name, bool private) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final request = await client.postUrl(Uri.parse('$api/user/repos'));
    request.headers
      ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
      ..set(HttpHeaders.authorizationHeader, 'Bearer $token')
      ..set(HttpHeaders.userAgentHeader, 'NoteDuo')
      ..contentType = ContentType.json;
    request.write(
      jsonEncode({
        'name': name,
        'private': private,
        'description': 'Notes, synced by Note Duo',
        'auto_init': false,
      }),
    );
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    switch (response.statusCode) {
      case 201:
        if (GitHubRepo.fromJson(jsonDecode(body)) case final repo?) return repo;
        throw GitServerError(response.statusCode);
      case 401:
        throw const GitAuthFailed();
      case 403:
        throw const GitForbidden();
      case 422 || 400:
        throw GitHubRepoRefused(refusalReason(body));
      case final status:
        throw GitServerError(status);
    }
  } on SocketException catch (e) {
    throw GitNetworkError(e.message);
  } on HandshakeException catch (e) {
    throw GitNetworkError(e.message);
  } finally {
    client.close(force: true);
  }
}

/// GitHub's reason in a refusal's JSON: its first error's message (capitalized), else the
/// whole answer's.
@visibleForTesting
String refusalReason(String body) {
  final json = (() {
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  })();
  if (json is! Map) return 'GitHub refused the name.';
  final errors = json['errors'];
  final first = errors is List && errors.isNotEmpty ? errors.first : null;
  final message = first is Map && first['message'] is String ? first['message'] as String : json['message'];
  if (message is! String || message.isEmpty) return 'GitHub refused the name.';
  return '${message[0].toUpperCase()}${message.substring(1)}${message.endsWith('.') ? '' : '.'}';
}

Future<List<GitHubRepo>> _fetch(String api, String token, int maxPages) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  final repos = <GitHubRepo>[];
  try {
    for (var page = 1; page <= maxPages; page++) {
      final uri = Uri.parse(
        '$api/user/repos',
      ).replace(queryParameters: {'per_page': '100', 'sort': 'pushed', 'page': '$page'});
      final request = await client.getUrl(uri);
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        ..set(HttpHeaders.authorizationHeader, 'Bearer $token')
        ..set(HttpHeaders.userAgentHeader, 'NoteDuo');
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      switch (response.statusCode) {
        case 200:
          break;
        case 401:
          throw const GitAuthFailed();
        case 403:
          throw const GitForbidden();
        case final status:
          throw GitServerError(status);
      }
      final json = jsonDecode(body);
      if (json is! List) throw GitServerError(response.statusCode);
      repos.addAll(json.map(GitHubRepo.fromJson).nonNulls);
      if (json.length < 100) break;
    }
    return repos;
  } on SocketException catch (e) {
    throw GitNetworkError(e.message);
  } on HandshakeException catch (e) {
    throw GitNetworkError(e.message);
  } finally {
    client.close(force: true);
  }
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sync/sync.dart';

/// What a host says about a token: whose it is and when it expires.
typedef TokenInfo = ({String? login, DateTime? expires});

/// Asks [host] about [token]: GitHub only (null for other hosts). Throws [GitAuthFailed] when the
/// token is refused, [GitOffline] or [GitNetworkError] when the host can't be reached.
typedef GitTokenCheck = Future<TokenInfo?> Function(String host, String token);

final gitTokenCheckProvider = Provider<GitTokenCheck>((ref) => checkGitHubToken);

Future<TokenInfo?> checkGitHubToken(String host, String token) async {
  if (host.toLowerCase() != 'github.com') return null;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final request = await client.getUrl(Uri.parse('https://api.github.com/user'));
    request.headers
      ..set(HttpHeaders.authorizationHeader, 'Bearer $token')
      ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
      ..set(HttpHeaders.userAgentHeader, 'NoteDuo');
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode == 401) throw const GitAuthFailed();
    if (response.statusCode == 403) throw const GitForbidden();
    if (response.statusCode >= 400) throw GitServerError(response.statusCode);
    final json = jsonDecode(body);
    return (
      login: json is Map && json['login'] is String ? json['login'] as String : null,
      expires: parseTokenExpiry(response.headers.value('github-authentication-token-expiration')),
    );
  } on SocketException catch (e) {
    throw GitNetworkError(e.message);
  } on HandshakeException catch (e) {
    throw GitNetworkError(e.message);
  } finally {
    client.close(force: true);
  }
}

/// GitHub's `github-authentication-token-expiration` header: "2026-12-01 10:00:00 UTC",
/// "2026-12-01 10:00:00 +0100" or "2026-12-01".
DateTime? parseTokenExpiry(String? header) {
  final match = RegExp(
    r'^(\d{4}-\d{2}-\d{2})(?:[ T](\d{2}:\d{2}:\d{2}))?\s*(UTC|Z|[+-]\d{2}:?\d{2})?$',
  ).firstMatch(header?.trim() ?? '');
  if (match == null) return null;
  final zone = switch (match[3]) {
    null || 'UTC' || 'Z' => 'Z',
    final z => z.contains(':') ? z : '${z.substring(0, 3)}:${z.substring(3)}',
  };
  return DateTime.tryParse('${match[1]}T${match[2] ?? '00:00:00'}$zone');
}

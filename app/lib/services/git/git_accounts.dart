import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sync/sync.dart';

import '../app_directories.dart';
import '../atomic_file.dart';
import '../vault_record.dart';
import '../vault_registry.dart' show noRetry;
import 'github_sign_in.dart';

/// A git hosting account: a host, a user name and a personal access token. The list is device state
/// (`git-accounts.json` in Application Support); tokens are in the Keychain, never in a vault and
/// never in that file.
@immutable
final class GitAccount {
  GitAccount({
    required this.id,
    required String host,
    required this.username,
    this.login,
    this.tokenExpires,
    this.lastFailure,
    required this.added,
    this.oauth = false,
  }) : host = host.toLowerCase();

  final String id;

  /// "github.com"
  final String host;

  /// Any name works with a GitHub token; GitLab wants the user name (or "oauth2").
  final String username;

  /// The host's login, when a token check said ("octocat").
  final String? login;

  /// When the token stops working, when the host said.
  final DateTime? tokenExpires;

  /// When the host refused the token; cleared by a sync that works or a new token.
  final DateTime? lastFailure;
  final DateTime added;

  /// Signed in with the GitHub App (internal 132): its Keychain item is [OAuthTokens], renewed
  /// before they end; [tokenExpires] is when it must sign in again. Else a token pasted in.
  final bool oauth;

  String get displayName => '${login ?? username} · $host';
  bool isExpired(DateTime now) => tokenExpires?.isBefore(now) ?? false;

  GitAccount copyWith({
    String? username,
    String? login,
    DateTime? tokenExpires,
    DateTime? Function()? lastFailure,
  }) => GitAccount(
    id: id,
    host: host,
    username: username ?? this.username,
    login: login ?? this.login,
    tokenExpires: tokenExpires ?? this.tokenExpires,
    lastFailure: lastFailure == null ? this.lastFailure : lastFailure(),
    added: added,
    oauth: oauth,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'host': host,
    'username': username,
    'login': ?login,
    'tokenExpires': ?tokenExpires?.toUtc().toIso8601String(),
    'lastFailure': ?lastFailure?.toUtc().toIso8601String(),
    'added': added.toUtc().toIso8601String(),
    if (oauth) 'oauth': true,
  };

  /// Null for an entry this version can't read.
  static GitAccount? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], host = json['host'], username = json['username'];
    if (id is! String || host is! String || username is! String) return null;
    DateTime? date(Object? v) => v is String ? DateTime.tryParse(v) : null;
    return GitAccount(
      id: id,
      host: host,
      username: username,
      login: json['login'] is String ? json['login'] as String : null,
      tokenExpires: date(json['tokenExpires']),
      lastFailure: date(json['lastFailure']),
      added: date(json['added']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      oauth: json['oauth'] == true,
    );
  }
}

/// Where tokens are kept: the Keychain ([KeychainTokenStore]), memory in tests.
abstract interface class GitTokenStore {
  Future<String?> token(String accountId);
  Future<void> setToken(String accountId, String token);
  Future<void> removeToken(String accountId);
}

/// Tokens in the Keychain, this device only, readable after the first unlock (a push when the app
/// goes to the background must work with the phone locked). On the Mac, the login keychain (no
/// keychain-sharing entitlement needed).
final class KeychainTokenStore implements GitTokenStore {
  const KeychainTokenStore();

  static const _service = 'app.noteduo.git-token';
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accountName: _service,
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
    mOptions: MacOsOptions(
      accountName: _service,
      accessibility: KeychainAccessibility.first_unlock_this_device,
      usesDataProtectionKeychain: false,
    ),
  );

  @override
  Future<String?> token(String accountId) => _storage.read(key: accountId);
  @override
  Future<void> setToken(String accountId, String token) => _storage.write(key: accountId, value: token);
  @override
  Future<void> removeToken(String accountId) => _storage.delete(key: accountId);
}

final class MemoryTokenStore implements GitTokenStore {
  final tokens = <String, String>{};
  @override
  Future<String?> token(String accountId) async => tokens[accountId];
  @override
  Future<void> setToken(String accountId, String token) async => tokens[accountId] = token;
  @override
  Future<void> removeToken(String accountId) async => tokens.remove(accountId);
}

/// The accounts, shared by every vault; the sync asks it for credentials and tells it when a token
/// works or is refused.
final class GitAccountStore extends ChangeNotifier implements SyncAccounts {
  GitAccountStore._(this.path, this.tokens, this._accounts, this._refresh, DateTime Function()? now)
    : _now = now ?? DateTime.now;

  /// Accounts in memory only (widget tests).
  GitAccountStore.memory([GitTokenStore? tokens, TokenRefresh? refresh, DateTime Function()? now])
    : this._(null, tokens ?? MemoryTokenStore(), [], refresh, now);

  /// Reads the list at [path] (none or unreadable: empty). [refresh] renews a signed-in
  /// account's tokens.
  static Future<GitAccountStore> load(
    String path,
    GitTokenStore tokens, {
    TokenRefresh? refresh,
    DateTime Function()? now,
  }) async {
    var accounts = <GitAccount>[];
    try {
      final json = jsonDecode(await File(path).readAsString());
      if (json is List) accounts = [for (final a in json) ?GitAccount.fromJson(a)];
    } on Object {
      // Missing or unreadable: no accounts (tokens stay in the Keychain).
    }
    return GitAccountStore._(path, tokens, accounts, refresh, now);
  }

  /// `null` path: nothing is written (tests).
  final String? path;
  final GitTokenStore tokens;
  List<GitAccount> _accounts;
  final TokenRefresh? _refresh;
  final DateTime Function() _now;
  Future<void> _renewals = Future.value();

  List<GitAccount> get accounts => List.unmodifiable(_accounts);
  GitAccount? account(String? id) => _accounts.where((a) => a.id == id).firstOrNull;
  List<GitAccount> forHost(String host) => [
    for (final a in _accounts)
      if (a.host == host.toLowerCase()) a,
  ];

  /// A new account for [host] with [token] (trimmed), or [existing] with a new token.
  Future<GitAccount> save({
    GitAccount? existing,
    required String host,
    required String username,
    String? token,
    String? login,
    DateTime? tokenExpires,
  }) async {
    final account =
        existing?.copyWith(
          username: username,
          login: login,
          tokenExpires: tokenExpires,
          lastFailure: () => null,
        ) ??
        GitAccount(
          id: VaultRecord.newId(),
          host: host,
          username: username,
          login: login,
          tokenExpires: tokenExpires,
          added: DateTime.now(),
        );
    if (token != null) await tokens.setToken(account.id, token.trim());
    final i = _accounts.indexWhere((a) => a.id == account.id);
    _accounts = [..._accounts];
    i < 0 ? _accounts.add(account) : _accounts[i] = account;
    await _persist();
    return account;
  }

  /// The account [login] signed in with on [host] (the one it had, with new tokens).
  Future<GitAccount> saveSignedIn({
    required String host,
    required String login,
    required OAuthTokens tokens,
  }) async {
    final existing = _accounts
        .where((a) => a.oauth && a.host == host.toLowerCase() && a.login == login)
        .firstOrNull;
    final account =
        existing?.copyWith(tokenExpires: tokens.refreshExpires, lastFailure: () => null) ??
        GitAccount(
          id: VaultRecord.newId(),
          host: host,
          username: login,
          login: login,
          tokenExpires: tokens.refreshExpires,
          added: _now(),
          oauth: true,
        );
    await this.tokens.setToken(account.id, tokens.encode());
    final i = _accounts.indexWhere((a) => a.id == account.id);
    _accounts = [..._accounts];
    i < 0 ? _accounts.add(account) : _accounts[i] = account;
    await _persist();
    return account;
  }

  Future<void> remove(GitAccount account) async {
    await tokens.removeToken(account.id);
    _accounts = [..._accounts.where((a) => a.id != account.id)];
    await _persist();
  }

  /// A signed-in account's tokens are renewed first when they are about to end; a refused
  /// renewal throws [GitAuthFailed] (sign in again).
  Future<GitCredentials?> credentialsFor(GitAccount account) async {
    final token = await tokens.token(account.id);
    if (token == null) return null;
    if (!account.oauth) {
      return GitCredentials(username: account.username.isEmpty ? 'git' : account.username, token: token);
    }
    var signedIn = OAuthTokens.decode(token);
    if (signedIn != null && signedIn.isStale(_now())) signedIn = await _renewed(account);
    return signedIn == null ? null : GitCredentials(username: 'x-access-token', token: signedIn.access);
  }

  /// One renewal at a time (a refresh token works once): each reads the tokens again, so one
  /// renewed meanwhile isn't renewed twice.
  Future<OAuthTokens?> _renewed(GitAccount account) {
    final result = _renewals.then((_) async {
      final current = OAuthTokens.decode(await tokens.token(account.id));
      final refresh = _refresh, refreshToken = current?.refresh;
      if (current == null || refresh == null || refreshToken == null || !current.isStale(_now())) {
        return current;
      }
      try {
        final fresh = await refresh(refreshToken);
        await tokens.setToken(account.id, fresh.encode());
        return fresh;
      } on GitAuthFailed {
        markFailed(account.id);
        rethrow;
      }
    });
    _renewals = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  @override
  Future<GitCredentials?> credentials(String accountId) async {
    final account = this.account(accountId);
    return account == null ? null : credentialsFor(account);
  }

  @override
  void markFailed(String accountId) => _mark(accountId, failed: true);
  @override
  void markWorking(String accountId) => _mark(accountId, failed: false);

  void _mark(String accountId, {required bool failed}) {
    final i = _accounts.indexWhere((a) => a.id == accountId);
    if (i < 0 || (_accounts[i].lastFailure != null) == failed) return;
    _accounts = [..._accounts]
      ..[i] = _accounts[i].copyWith(lastFailure: () => failed ? DateTime.now() : null);
    unawaited(_persist());
  }

  /// Notifies, then writes the list (one write at a time, in order).
  Future<void> _persist() {
    notifyListeners();
    final path = this.path;
    if (path == null) return Future.value();
    final json = jsonEncode([for (final a in _accounts) a.toJson()]);
    return written = written.then((_) => writeFileAtomically(path, json)).catchError((Object _) {});
  }

  /// Completes when the last change is written.
  @visibleForTesting
  Future<void> written = Future.value();
}

/// The accounts (`git-accounts.json`, tokens in the Keychain); tests override it.
final gitAccountsProvider = FutureProvider<GitAccountStore>((ref) async {
  final dirs = await ref.watch(appDirectoriesProvider.future);
  final flow = ref.watch(gitHubSignInProvider);
  return GitAccountStore.load(
    '${dirs.support}/git-accounts.json',
    const KeychainTokenStore(),
    refresh: flow.refresh,
  );
}, retry: noRetry);

/// Renews a signed-in account's tokens with its refresh token.
typedef TokenRefresh = Future<OAuthTokens> Function(String refreshToken);

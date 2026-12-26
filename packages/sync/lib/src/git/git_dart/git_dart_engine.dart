// GitEngine on git_dart: opening, creating and cloning working copies.
import 'dart:io';

import 'package:git_dart/git_dart.dart';
import 'package:path/path.dart' as p;
import 'package:vault/vault.dart' show whileSharedSync;

import '../git_backend.dart';
import '../git_errors.dart';
import '../git_types.dart';
import 'git_dart_backend.dart';
import 'git_rules.dart';
import 'http_exchange.dart';
import 'remote_refs.dart' as refs;

final class GitDartEngine implements GitEngine {
  /// [http] makes the HTTP client for each exchange (default: dart:io's). The app can pass
  /// one over URLSession (cellular rules, system proxies).
  const GitDartEngine({this.http});
  final GitHttpClientFactory? http;

  @override
  bool exists(String folder) => File(p.join(folder, '.git', 'HEAD')).existsSync();

  @override
  Future<GitBackend> open(String folder) async => GitDartBackend.open(folder, http: http);

  @override
  Future<GitBackend> create(String folder, {String branch = 'main'}) async {
    Directory(folder).createSync(recursive: true);
    final git = Repository.init(folder, defaultBranch: branch);
    // Desktop git on a Mac reads decomposed names from disk as composed ones, like our scan.
    ConfigWriter(git.gitDirectory).set('core.precomposeunicode', 'true', ConfigScope.local);
    // The built-in rules, for desktop git too.
    File(p.join(git.gitDirectory, 'info', 'exclude'))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('${builtInIgnores.join('\n')}\n');
    git.close();
    return GitDartBackend.open(folder, http: http);
  }

  @override
  Future<GitBackend> clone(
    String folder, {
    required String url,
    String? branch,
    GitCredentials? credentials,
    int? depth,
    GitFilter? filter,
    GitProgressCallback? progress,
  }) async {
    if (exists(folder)) throw StateError('$folder already holds a git repository');
    progress?.call(const GitProgress(GitPhase.connecting));
    final remote = await listRemote(url, credentials: credentials);
    final chosen = branch ?? remote.defaultBranch ?? remote.branches.firstOrNull ?? 'main';
    final existed = Directory(folder).existsSync();
    final backend = await create(folder, branch: chosen);
    try {
      await backend.setRemote(url, branch: chosen);
      await backend.setFilter(filter);
      if (await backend.fetch(credentials: credentials, depth: depth, progress: progress) != null) {
        await backend.finishClone(progress: progress);
      }
      return backend;
    } on GitFilterUnavailable {
      await backend.close(); // downloaded: open it again once the key is known
      rethrow;
    } on Object {
      await backend.close();
      // Nothing half-made stays behind.
      final target = existed ? Directory(p.join(folder, '.git')) : Directory(folder);
      try {
        if (target.existsSync()) whileSharedSync(() => target.deleteSync(recursive: true));
      } on FileSystemException {
        // Windows keeps a file another program has open; what went wrong first is what to tell.
      }
      rethrow;
    }
  }

  @override
  Future<RemoteRefs> listRemote(String url, {GitCredentials? credentials}) =>
      refs.listRemote(url, credentials: credentials, client: http);
}

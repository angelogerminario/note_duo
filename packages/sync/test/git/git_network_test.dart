// Real HTTPS against GitHub. Off by default:
//   SYNC_NET=1 dart test test/git/git_network_test.dart                       (public repo)
//   SYNC_REPO=https://github.com/<you>/<throwaway>.git SYNC_TOKEN=<fine-grained PAT> dart test …
// The PAT test writes to SYNC_REPO (a throwaway repo, never the real vault).
@Tags(['network'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:git_crypt/git_crypt.dart';
import 'package:path/path.dart' as p;
import 'package:sync/sync.dart';
import 'package:test/test.dart';

import 'support/sandbox.dart';

void main() {
  final env = Platform.environment;
  late Directory scratch;
  setUp(() => scratch = Directory.systemTemp.createTempSync('sync-net-'));
  tearDown(() => scratch.deleteSync(recursive: true));

  test('clones a public GitHub repository', () async {
    final folder = p.join(scratch.path, 'hello');
    final watch = Stopwatch()..start();
    final refs = await engine.listRemote('https://github.com/octocat/Hello-World.git');
    expect(refs.defaultBranch, 'master');
    final repo = await engine.clone(folder, url: 'https://github.com/octocat/Hello-World.git');
    printOnFailure('public clone: ${watch.elapsedMilliseconds} ms');
    expect(await repo.branch(), 'master');
    expect(File(p.join(folder, 'README')).existsSync(), isTrue);
    expect(await repo.status(), isEmpty);
    await expectLater(engine.listRemote('https://github.com/octocat/no-such-repo-${DateTime.now().millisecondsSinceEpoch}.git'),
        throwsA(isA<GitException>()));
  }, skip: env['SYNC_NET'] == null && env['SYNC_REPO'] == null ? 'set SYNC_NET=1' : null);

  test('two phones sync an encrypted vault through GitHub with a PAT', () async {
    final url = env['SYNC_REPO']!;
    final credentials = GitCredentials(username: 'x-access-token', token: env['SYNC_TOKEN']!);
    // A fixed key for the throwaway repo only (so reruns can read earlier runs), never the vault's.
    Uint8List bytes(String seed, int n) => Uint8List.fromList(
        [for (var i = 0; n > i * 32; i++) ...sha256.convert(utf8.encode('$seed$i')).bytes].sublist(0, n));
    final filter = GitCryptFilter(GitCryptKey(bytes('sync-throwaway-aes', 32), bytes('sync-throwaway-hmac', 64)));
    final dir = 'run ${DateTime.now().toIso8601String().replaceAll(':', '.')}';

    Future<GitBackend> phone(String name) =>
        engine.clone(p.join(scratch.path, name), url: url, credentials: credentials, filter: filter);

    final a = p.join(scratch.path, 'a');
    final repoA = await phone('a');
    write(a, '.gitattributes', GitCryptFilter.attributesAdding(read(a, '.gitattributes')));
    write(a, '$dir/Note.md', 'one\ntwo\nthree\n');
    write(a, '$dir/Città ✓.md', 'unicode\n');
    await repoA.commitWorkTree('phone A', testAuthor);
    await repoA.push(credentials: credentials);

    final b = p.join(scratch.path, 'b');
    final repoB = await phone('b');
    expect(read(b, '$dir/Città ✓.md'), 'unicode\n');
    final stored = await repoB.storedSamples(limit: 100);
    expect(stored.every(GitCrypt.isEncrypted), isTrue, reason: 'GitHub only ever sees ciphertext');

    // Concurrent edits on different lines: B's push is stale, B merges and pushes.
    write(a, '$dir/Note.md', 'ONE\ntwo\nthree\n');
    await repoA.commitWorkTree('A edits', testAuthor);
    await repoA.push(credentials: credentials);
    write(b, '$dir/Note.md', 'one\ntwo\nTHREE\n');
    await repoB.commitWorkTree('B edits', testAuthor);
    await expectLater(repoB.push(credentials: credentials), throwsA(const GitPushRejectedStale()));
    final remote = (await repoB.fetch(credentials: credentials))!;
    final pending = (await prepare(repoB, remote))!;
    expect(await complete(repoB, pending), isEmpty);
    await repoB.push(credentials: credentials);
    final pendingA = (await prepare(repoA, (await repoA.fetch(credentials: credentials))!))!;
    await complete(repoA, pendingA);
    expect(read(a, '$dir/Note.md'), 'ONE\ntwo\nTHREE\n');
    expect(await repoA.status(), isEmpty);
    expect(await repoA.unpushedCount(), 0);
  }, skip: env['SYNC_REPO'] == null || env['SYNC_TOKEN'] == null ? 'set SYNC_REPO and SYNC_TOKEN' : null);
}

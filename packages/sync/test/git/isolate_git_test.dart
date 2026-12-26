// IsolateGitEngine: working copies in worker isolates (the whole git and policy suite also
// runs through it with SYNC_ISOLATE=1). Here: what the worker adds — progress across
// isolates, errors keeping their type, close, a failed start.
import 'dart:isolate';

import 'package:sync/sync.dart';
import 'package:test/test.dart';

import 'support/sandbox.dart';

const isolated = IsolateGitEngine();

GitEngine _named() => const _NamedEngine();

/// Reports the isolate it runs in (as a branch name), to see the work leave the caller's.
final class _NamedEngine implements GitEngine {
  const _NamedEngine();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  @override
  Future<GitBackend> open(String folder) async => _NamedBackend(folder);
}

final class _NamedBackend implements GitBackend {
  _NamedBackend(this.folder);
  @override
  final String folder;
  @override
  Future<String> branch() async => Isolate.current.debugName ?? '';
  @override
  Future<void> close() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late GitSandbox box;
  setUp(() async => box = await GitSandbox.create());
  tearDown(() => box.cleanup());

  test('calls run in the worker', () async {
    final repo = await const IsolateGitEngine(_named).open('/nowhere');
    expect(repo.folder, '/nowhere');
    expect(await repo.branch(), 'git');
    expect(Isolate.current.debugName, isNot('git'));
    await repo.close();
  });

  test('a clone reports progress, then the copy works like any other', () async {
    box.cloneMac();
    box.macCommit({'Note.md': 'hello\n', 'Sub/Other.md': 'there\n'});
    final phases = <GitPhase>[];
    final repo = await isolated.clone(
      box.folder('phone'),
      url: box.url,
      progress: (p) => phases.add(p.phase),
    );
    expect(phases.first, GitPhase.connecting);
    expect(phases, contains(GitPhase.writingFiles));
    expect(read(box.folder('phone'), 'Note.md'), 'hello\n');
    expect(await repo.branch(), 'main');
    expect(await repo.status(), isEmpty);

    write(box.folder('phone'), 'Note.md', 'hello again\n');
    final commit = await repo.commitWorkTree('edit', testAuthor);
    expect(commit!.changes.single.path, 'Note.md');
    await repo.push();
    expect(await repo.unpushedCount(), 0);

    box
      ..macPull()
      ..macCommit({'Note.md': 'from the Mac\n'});
    final fetched = <GitPhase>[];
    final theirs = await repo.fetch(progress: (p) => fetched.add(p.phase));
    expect(theirs, isNotNull);
    expect(fetched, isNotEmpty);
    await repo.close();
    await expectLater(repo.status(), throwsStateError);
  });

  test('errors keep their type across the isolates', () async {
    await expectLater(isolated.open(box.folder('missing')), throwsA(isA<GitNotARepository>()));
    await expectLater(
      isolated.listRemote(box.server.url('missing.git')),
      throwsA(isA<GitRepositoryNotFound>()),
    );
    final repo = await isolated.create(box.folder('phone'));
    await expectLater(repo.blob(GitId('0' * 40)), throwsA(isA<GitException>()));
    expect(await repo.head(), isNull, reason: 'the worker survives a failed call');
    await repo.close();
  });

  test('calls in flight finish before close ends the worker', () async {
    final repo = await isolated.create(box.folder('phone'));
    write(box.folder('phone'), 'A.md', 'a\n');
    final calls = [repo.status(), repo.commitWorkTree('first', testAuthor), repo.recentCommits()];
    await repo.close();
    final results = await Future.wait(calls);
    expect((results[0]! as List).single, isA<GitChange>());
    expect(results[1], isNotNull);
  });
}

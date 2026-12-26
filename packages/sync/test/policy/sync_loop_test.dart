// The sync loop's timing and error handling on a scripted backend, in fake time: commit 10 s
// after the last edit, check every 30 s (60 s after five quiet minutes), back off, pause for
// Retry-After, stop asking when only the user can help.
import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';
import 'package:vault/vault.dart';

import 'support/fake_backend.dart';

final class Rig {
  Rig({String? accountId, Map<String, String> tokens = const {}, bool autoSync = true, bool cellular = true, String? folder})
      : repo = FakeBackend(folder ?? '/fake/vault'),
        accounts = FakeAccounts(tokens) {
    repo.headId = repo.remoteId = const GitId('0000000000000000000000000000000000000000');
    sync = SyncController(
      repository: repo,
      settings: GitVaultSettings(
          remoteUrl: 'https://example.com/me/notes',
          branch: 'main',
          accountId: accountId,
          authorName: 'Phone',
          authorEmail: 'phone@x',
          deviceName: 'Phone',
          autoSync: autoSync,
          syncOnCellular: cellular),
      vault: vault,
      accounts: accounts,
      network: net,
      onTrouble: (error, _, during) => troubles.add('$during: $error'),
    );
  }

  /// What the app's error log got.
  final troubles = <String>[];

  final FakeBackend repo;
  final FakeAccounts accounts;
  final net = FakeNetwork();
  final vault = Vault(MemoryFileSystem());
  late final SyncController sync;
  final start = clock.now();

  SyncProblem? get problem => sync.state.problem;

  /// Seconds since the rig was made.
  int get now => clock.now().difference(start).inSeconds;

  void edit(String path) {
    repo.worktree = [...repo.worktree, GitChange(path, GitChangeKind.modified)];
    sync.noteLocalChange();
  }
}

void main() {
  void secs(FakeAsync fake, int s) => fake.elapse(Duration(seconds: s));

  test('changes are committed 10 s after the last edit', () {
    fakeAsync((fake) {
      final r = Rig();
      unawaited(r.sync.start());
      fake.flushMicrotasks();
      expect(r.repo.fetches, 1); // the vault opened
      r.edit('A.md');
      secs(fake, 2);
      expect(r.sync.state.pendingChanges, [const GitChange('A.md', GitChangeKind.modified)],
          reason: 'what waits to upload follows the edits before they are committed');
      secs(fake, 7);
      r.edit('B.md'); // still typing
      secs(fake, 9);
      expect(r.repo.messages, isEmpty);
      secs(fake, 1);
      expect(r.repo.messages, ['Phone: edited A, B\n\nDevice: Phone']);
      expect(r.sync.state.unpushedCount, 1);
      expect(r.sync.state.pendingChanges.map((c) => c.path), ['A.md', 'B.md'], reason: 'committed, not uploaded');
      expect(r.repo.pushes, 0);
      secs(fake, 11); // the next check uploads
      expect(r.repo.pushes, 1);
      expect(r.sync.state.unpushedCount, 0);
      expect(r.sync.state.pendingChanges, isEmpty);
    });
  });

  test('checks every 30 s, every 60 s after five quiet minutes, 30 s again after an edit', () {
    fakeAsync((fake) {
      final r = Rig();
      unawaited(r.sync.start());
      secs(fake, 330);
      expect(r.repo.fetches, 12); // 0, 30, … 330
      expect(r.sync.state.nextCheck, r.start.add(const Duration(seconds: 390)));
      secs(fake, 59);
      expect(r.repo.fetches, 12);
      secs(fake, 1);
      expect(r.repo.fetches, 13);
      r.edit('A.md');
      secs(fake, 10); // committed at 400: the next check is 30 s after the last one
      expect(r.sync.state.nextCheck, r.start.add(const Duration(seconds: 420)));
      secs(fake, 20);
      expect(r.repo.fetches, 14);
      expect(r.repo.pushes, 1);
    });
  });

  test('another device pushed: merged, then uploaded', () {
    fakeAsync((fake) {
      final r = Rig();
      r.repo.remoteMoves();
      unawaited(r.sync.syncNow());
      fake.flushMicrotasks();
      expect(r.repo.merges, 1);
      expect(r.repo.messages.single, 'Phone: merged changes from Mac\n\nDevice: Phone');
      expect(r.repo.pushes, 1);
      expect(r.problem, isNull);
      expect(r.sync.state.lastSync, isNotNull);
    });
  });

  test('failures back off: 30 s, 1, 2, 4… minutes up to 10; the Sync button ignores it', () {
    fakeAsync((fake) {
      final r = Rig();
      final times = <int>[];
      r.repo.fetchErrors.addAll(List.filled(8, const GitServerError(503)));
      r.sync.states.listen((_) {});
      unawaited(r.sync.start());
      fake.flushMicrotasks();
      var seen = 0;
      for (var t = 0; t <= 2200; t++) {
        if (r.repo.fetches > seen) {
          seen = r.repo.fetches;
          times.add(r.now);
        }
        secs(fake, 1);
      }
      expect(times, [0, 30, 90, 210, 450, 930, 1530, 2130]);
      final problem = r.problem;
      expect(problem, isA<SyncServerTrouble>());
      expect((problem! as SyncServerTrouble).retryAt, r.start.add(const Duration(seconds: 2730)));
      expect(problem.isTemporary, isTrue);

      unawaited(r.sync.syncNow());
      fake.flushMicrotasks();
      expect(r.repo.fetches, 9);
      expect(r.problem, isNull);
      expect(r.sync.state.nextCheck, clock.now().add(const Duration(seconds: 60)));
    });
  });

  GitUploadInterrupted cut({int kept = 0}) => GitUploadInterrupted(const GitNetworkError('reset'), kept: kept);

  test('an upload cut on the way goes on at once, for as long as more gets across', () {
    fakeAsync((fake) {
      final r = Rig()..edit('Notes.md');
      r.repo.pushErrors.addAll([for (var i = 1; i < 12; i++) cut(kept: i * 1000)]);
      unawaited(r.sync.syncNow());
      secs(fake, 20);
      expect(r.repo.pushes, 12);
      expect(r.repo.fetches, 1);
      expect(r.problem, isNull);
      expect(r.sync.state.unpushedCount, 0);
      expect(r.troubles, isEmpty);
    });
  });

  test('an upload that gets nothing across: two more tries, then longer and longer waits', () {
    fakeAsync((fake) {
      final r = Rig()..edit('Notes.md');
      r.repo.pushErrors.addAll(List.filled(9, cut()));
      unawaited(r.sync.start());
      secs(fake, 20);
      expect(r.repo.pushes, 3);
      final problem = r.problem! as SyncServerTrouble;
      expect(problem.upload, isTrue);
      expect(problem.cause, const GitNetworkError('reset'));
      expect(r.troubles, ['syncing: ${cut()}']);
      expect(r.sync.state.unpushedCount, 1);
      final waits = <int>[];
      for (var fetched = r.repo.fetches, last = r.now; r.problem != null; secs(fake, 1)) {
        if (r.repo.fetches == fetched) continue;
        fetched = r.repo.fetches;
        waits.add(r.now - last);
        last = r.now;
      }
      expect(waits, hasLength(2), reason: 'the next one went through');
      expect(waits.last, greaterThan(waits.first));
      expect(r.sync.state.unpushedCount, 0);
    });
  });

  test('the server out of reach: asked every two minutes at least, and when someone is back', () {
    fakeAsync((fake) {
      final r = Rig();
      r.repo.fetchErrors.addAll(List.filled(40, const GitNetworkError('no such host')));
      unawaited(r.sync.start());
      secs(fake, 1800);
      final before = r.repo.fetches;
      secs(fake, 360);
      expect(r.repo.fetches, before + 3);
      secs(fake, 60);
      r.sync
        ..setActive(false)
        ..setActive(true);
      fake.flushMicrotasks();
      expect(r.repo.fetches, before + 4);
    });
  });

  test('a commit with a file too big is made again without it, then uploaded', () {
    fakeAsync((fake) {
      final r = Rig()..edit('Notes.md');
      r.repo.pushErrors.add(const GitFileTooBig('Long one.mov', 200, 100));
      unawaited(r.sync.syncNow());
      secs(fake, 5);
      expect(r.repo.pushes, 2);
      expect(r.problem, isNull);
      expect(r.sync.state.tooBig, ['Long one.mov']);
    });
  });

  test("rate limits wait for the server's Retry-After, at least 30 s", () {
    fakeAsync((fake) {
      final r = Rig();
      r.repo.fetchErrors.addAll([const GitRateLimited(Duration(seconds: 120)), const GitRateLimited(Duration(seconds: 5))]);
      unawaited(r.sync.start());
      fake.flushMicrotasks();
      expect(r.problem, SyncRateLimited(r.start.add(const Duration(seconds: 120))));
      secs(fake, 119);
      expect(r.repo.fetches, 1);
      secs(fake, 1);
      expect(r.repo.fetches, 2);
      expect(r.problem, SyncRateLimited(r.start.add(const Duration(seconds: 150))));
      secs(fake, 30);
      expect(r.repo.fetches, 3);
      expect(r.problem, isNull);
    });
  });

  test('problems only the user can fix stop the checks; coming back to the app retries', () {
    fakeAsync((fake) {
      final r = Rig(accountId: 'A', tokens: {'A': 'token'});
      r.repo.fetchErrors.add(const GitAuthFailed());
      unawaited(r.sync.start());
      fake.flushMicrotasks();
      expect(r.problem, const SyncAuthFailed());
      expect(r.accounts.failed, ['A']);
      secs(fake, 600);
      expect(r.repo.fetches, 1);
      r.sync
        ..setActive(false)
        ..setActive(true);
      fake.flushMicrotasks();
      expect(r.repo.fetches, 2);
      expect(r.problem, isNull);
      expect(r.accounts.working, ['A']);
    });
  });

  test("an account whose token isn't here: nothing is asked", () {
    fakeAsync((fake) {
      final r = Rig(accountId: 'A');
      unawaited(r.sync.start());
      secs(fake, 120);
      expect(r.problem, const SyncNoAccount());
      expect(r.repo.fetches, 0);
    });
  });

  test('offline: waits; the network coming back syncs at once', () {
    fakeAsync((fake) {
      final r = Rig();
      r.net.current = const NetworkPath(available: false);
      unawaited(r.sync.start());
      secs(fake, 100);
      expect(r.problem, const SyncOffline());
      expect(r.repo.fetches, 0);
      r.net.set(const NetworkPath());
      fake.flushMicrotasks();
      expect(r.repo.fetches, 1);
      expect(r.problem, isNull);
    });
  });

  test('cellular with sync on cellular off: waits for Wi-Fi', () {
    fakeAsync((fake) {
      final r = Rig(cellular: false);
      r.net.current = const NetworkPath(expensive: true);
      unawaited(r.sync.start());
      secs(fake, 100);
      expect(r.problem, const SyncWaitingForWifi());
      expect(r.repo.fetches, 0);
      r.net.set(const NetworkPath());
      fake.flushMicrotasks();
      expect(r.repo.fetches, 1);
    });
  });

  test('no checks in the background; back in the foreground checks if the last is old', () {
    fakeAsync((fake) {
      final r = Rig();
      unawaited(r.sync.start());
      fake.flushMicrotasks();
      r.sync.setActive(false);
      secs(fake, 300);
      expect(r.repo.fetches, 1);
      r.sync.setActive(true);
      fake.flushMicrotasks();
      expect(r.repo.fetches, 2);
      secs(fake, 10);
      r.sync
        ..setActive(false)
        ..setActive(true);
      fake.flushMicrotasks();
      expect(r.repo.fetches, 2); // checked 10 s ago
    });
  });

  test('going to the background commits and uploads, then stops checking', () {
    fakeAsync((fake) {
      final r = Rig();
      unawaited(r.sync.start());
      fake.flushMicrotasks();
      r.edit('A.md');
      unawaited(r.sync.syncBeforeBackground());
      fake.flushMicrotasks();
      expect(r.repo.messages, hasLength(1));
      expect(r.repo.pushes, 1);
      secs(fake, 600);
      expect(r.repo.fetches, 2);
      expect(r.repo.messages, hasLength(1)); // the commit timer was cancelled
    });
  });

  test('without a token: changes come in, uploads stop after the first refusal', () {
    fakeAsync((fake) {
      final r = Rig();
      r.repo.pushErrors.add(const GitAuthFailed());
      r.edit('A.md');
      unawaited(r.sync.syncNow());
      fake.flushMicrotasks();
      expect(r.problem, const SyncReadOnly());
      expect(r.problem!.isTemporary, isTrue);
      unawaited(r.sync.syncNow());
      fake.flushMicrotasks();
      expect(r.repo.fetches, 2);
      expect(r.repo.pushes, 1);
    });
  });

  test('a push rejected because another device pushed first: fetch, merge, push again', () {
    fakeAsync((fake) {
      final r = Rig();
      r.repo.pushErrors.addAll([const GitPushRejectedStale(), const GitPushRejectedStale()]);
      r.edit('A.md');
      unawaited(r.sync.syncNow());
      fake.flushMicrotasks();
      expect((r.repo.fetches, r.repo.pushes), (3, 3));
      expect(r.problem, isNull);

      r.repo.pushErrors.addAll(List.filled(3, const GitPushRejectedStale()));
      r.edit('B.md');
      unawaited(r.sync.syncNow());
      fake.flushMicrotasks();
      expect((r.repo.fetches, r.repo.pushes), (6, 6));
      expect(r.problem, isNull); // retried later, quietly
    });
  });

  test('requests during a cycle queue one more; more requests join it', () {
    fakeAsync((fake) {
      final r = Rig();
      final gate = r.repo.fetchGate = Completer<void>();
      final first = r.sync.syncNow();
      fake.flushMicrotasks();
      expect(r.repo.fetches, 1);
      final second = r.sync.syncNow(), third = r.sync.syncNow();
      expect(identical(second, third), isTrue);
      expect(identical(first, second), isFalse);
      r.repo.fetchGate = null;
      gate.complete();
      fake.flushMicrotasks();
      expect(r.repo.fetches, 2);
    });
  });

  test('waking the loop early leaves one timer, never a pile of stale ones', () {
    fakeAsync((fake) {
      final r = Rig();
      unawaited(r.sync.start());
      fake.flushMicrotasks();
      for (var i = 0; i < 20; i++) {
        r.sync
          ..noteLocalChange()
          ..setActive(false)
          ..setActive(true);
        fake.flushMicrotasks();
      }
      // The next check, the pending commit, the refresh of what waits to upload and the
      // vault's poll.
      expect(fake.pendingTimers.where((t) => !t.isPeriodic), hasLength(3));
      expect(fake.periodicTimerCount, 1);
    });
  });

  test('a rewritten remote stops sync until the user merges anyway', () {
    fakeAsync((fake) {
      final r = Rig();
      r.repo
        ..ancestor = false
        ..remoteMoves();
      unawaited(r.sync.start());
      fake.flushMicrotasks();
      expect(r.problem, const SyncRemoteRewritten());
      expect(r.repo.merges, 0);
      secs(fake, 600);
      expect(r.repo.fetches, 1);
      // Coming back to the app asks again: still rewritten (fetch moved the tracking branch,
      // the controller remembers where it was).
      r.sync
        ..setActive(false)
        ..setActive(true);
      fake.flushMicrotasks();
      expect(r.repo.fetches, 2);
      expect(r.problem, const SyncRemoteRewritten());
      unawaited(r.sync.mergeRewrittenRemote());
      fake.flushMicrotasks();
      expect(r.repo.merges, 1);
      expect(r.repo.pushes, 1);
      expect(r.problem, isNull);
    });
  });

  test('an encrypted vault without its key commits and downloads nothing', () {
    fakeAsync((fake) {
      final r = Rig();
      r.repo.attributes = '* filter=git-crypt diff=git-crypt\n';
      unawaited(r.sync.start());
      fake.flushMicrotasks();
      expect(r.problem, const SyncEncryptionLocked());
      expect(r.sync.state.isEncrypted, isTrue);
      r.edit('A.md');
      secs(fake, 600);
      unawaited(r.sync.syncNow());
      fake.flushMicrotasks();
      expect(r.repo.messages, isEmpty);
      expect(r.repo.fetches, 0);
      expect(r.problem, const SyncEncryptionLocked());
    });
  });

  test('auto sync off: commits, but only the Sync button talks to the remote', () {
    fakeAsync((fake) {
      final r = Rig(autoSync: false);
      unawaited(r.sync.start());
      r.edit('A.md');
      secs(fake, 600);
      expect(r.repo.messages, hasLength(1));
      expect(r.repo.fetches, 0);
      unawaited(r.sync.syncNow());
      fake.flushMicrotasks();
      expect((r.repo.fetches, r.repo.pushes), (1, 1));
    });
  });

  test('the state stream reports the phases', () {
    fakeAsync((fake) {
      final r = Rig();
      final phases = <SyncPhase>[];
      r.sync.states.listen((s) {
        if (phases.lastOrNull != s.phase) phases.add(s.phase);
      });
      r.repo.remoteMoves();
      // One emission per event-loop turn: the gate splits the cycle into visible steps.
      final gate = r.repo.fetchGate = Completer<void>();
      unawaited(r.sync.syncNow());
      fake.flushMicrotasks();
      gate.complete();
      fake.flushMicrotasks();
      expect(phases, containsAllInOrder([SyncPhase.checking, SyncPhase.downloading, SyncPhase.idle]));
      expect(phases.last, SyncPhase.idle);
      expect(r.sync.state.nextCheck, isNull); // not started: no timer
      expect(r.sync.state.progress, isNull);
    });
  });

  test('the state tells how far a download and an upload are, only while they run', () {
    fakeAsync((fake) {
      final r = Rig();
      final told = <String>{};
      r.sync.states.listen((s) {
        if (s.progress case final p?) told.add('${s.phase.name}: $p ${p.fraction}');
      });
      r.repo.remoteMoves();
      r.edit('A.md');
      final gate = r.repo.pushGate = Completer<void>();
      unawaited(r.sync.syncNow());
      fake.flushMicrotasks();
      expect(r.sync.state.phase, SyncPhase.uploading);
      expect(r.sync.state.progress?.fraction, 0.75);
      gate.complete();
      fake.flushMicrotasks();
      expect(told, contains('uploading: uploading 30/40 0.75'));
      expect((r.sync.state.phase, r.sync.state.progress), (SyncPhase.idle, null));
    });
  });

  test('a new account clears the problem and syncs again', () async {
    final dir = Directory.systemTemp.createTempSync('sync-loop-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final r = Rig(folder: dir.path, tokens: {'A': 'token'});
    r.repo.pushErrors.add(const GitAuthFailed());
    r.edit('A.md');
    await r.sync.syncNow();
    expect(r.problem, const SyncReadOnly());
    await r.sync.updateSettings(r.sync.settings.copyWith(accountId: 'A'));
    await r.sync.syncNow();
    expect(r.problem, isNull);
    expect(r.repo.pushes, 2);
    expect((await GitVaultSettings.load(dir.path))?.accountId, 'A');
    await r.sync.stop();
    expect(r.repo.closed, isTrue);
  });
}

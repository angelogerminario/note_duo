import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/git_ui/sync_status.dart';
import 'package:note_duo/git_ui/sync_words.dart';
import 'package:note_duo/services/services.dart';
import 'package:sync/sync.dart';

import '../bootstrap/support.dart';
import 'fake_sync.dart';

// The sync panel, the sidebar's status button and attention row, and the app's lifecycle, on
// a fake sync.

Future<void> openPanel(WidgetTester tester) async {
  await tester.tap(key('git-sync-status'));
  await tester.pumpAndSettle();
}

Future<void> pumpGit(WidgetTester tester, FakeSync sync) => pumpNoteDuo(
  tester,
  FakeVaultHost(),
  MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
  sync: sync,
);

void main() {
  final now = DateTime(2026, 11, 24, 12);

  test('the status line and the icon say what the sync does', () {
    expect(syncStatusLine(state(phase: SyncPhase.downloading), now), 'Downloading…');
    expect(
      syncStatusLine(state(lastSync: now.subtract(const Duration(minutes: 5))), now),
      'Synced 5 minutes ago',
    );
    expect(syncStatusLine(state(unpushed: 1, lastSync: now), now), '1 change not uploaded');
    expect(
      syncStatusLine(
        state(
          unpushed: 1,
          pending: const [GitChange('A.md', GitChangeKind.added), GitChange('B.md', GitChangeKind.modified)],
        ),
        now,
      ),
      '2 changes not uploaded',
      reason: 'the files the next upload changes, saved or not',
    );
    expect(syncStatusLine(state(), now), 'Not synced yet');
    expect(
      syncStatusLine(state(problem: SyncRateLimited(now.add(const Duration(minutes: 3)))), now),
      'Server busy. Retrying in 3 minutes.',
    );
    expect(syncStatusLine(state(problem: const SyncAuthFailed()), now, signedIn: true), contains('GitHub ended the connection'));
    final cut = SyncServerTrouble(
      const GitNetworkError('Connection reset by peer'),
      now.add(const Duration(minutes: 2)),
      upload: true,
    );
    expect(
      syncStatusLine(state(unpushed: 1, problem: cut), now),
      'The upload was interrupted. Retrying in 2 minutes.',
      reason: 'not “offline”, and not silent',
    );
    expect(syncProblemExplanation(cut), contains('Connection reset by peer'));
    expect(syncNeedsAttention(state(problem: const SyncOffline())), isFalse);
    expect(syncNeedsAttention(state(problem: const SyncRemoteRewritten())), isTrue);
    expect(remoteLabel(settings), 'GitHub › octo/notes · main');
    expect(noteName('Daily/2026-11-24.md'), '2026-11-24');
  });

  testWidgets('files too big for the host are named in the panel', (tester) async {
    final s = state(lastSync: now);
    await pumpGit(
      tester,
      FakeSync(SyncState(settings: s.settings, lastSync: s.lastSync, tooBig: const ['Videos/Long one.mov'])),
    );
    await openPanel(tester);
    await tester.ensureVisible(key('sync-too-big'));
    await tester.pumpAndSettle();
    expect(find.text('Videos/Long one.mov').hitTestable(), findsOneWidget);
  });

  testWidgets('no git, no status button; a git vault: the panel with Sync Now, its lists as pages', (
    tester,
  ) async {
    await pumpNoteDuo(tester, FakeVaultHost(), MemoryVaultRegistryStore(const VaultList([vaultA], 'a')));
    expect(key('git-sync-status'), findsNothing);
    await closeApp(tester);

    final sync = FakeSync(
      state(
        lastSync: DateTime.now().subtract(const Duration(minutes: 2)),
        unpushed: 2,
        pending: const [
          GitChange('Draft.md', GitChangeKind.added),
          GitChange('Ideas.md', GitChangeKind.modified),
        ],
        notices: [KeptEditedNotice(7, now, path: 'Plans.md', device: 'iPad')],
        commits: [
          CommitSummary(
            id: const GitId('a1'),
            summary: 'Edit Plans',
            message: 'Edit Plans',
            date: DateTime.now().subtract(const Duration(hours: 1)),
            authorName: 'Octo',
            device: 'iPad',
            parentCount: 1,
          ),
        ],
      ),
    );
    await pumpGit(tester, sync);
    // The status is the vault's picture (its line in its tooltip), not at the sidebar's foot.
    final vault = tester.getRect(key('open-vaults'));
    final status = tester.getRect(key('git-sync-status'));
    expect(status.right, lessThanOrEqualTo(vault.left), reason: 'the picture, before the name');
    expect(find.descendant(of: key('git-sync-status'), matching: key('vault-picture')), findsOneWidget);
    expect(status.center.dy, moreOrLessEquals(vault.center.dy, epsilon: 1), reason: 'on its row');
    expect(find.text('2 changes not uploaded'), findsNothing, reason: 'no line in the sidebar');
    await tester.tap(key('git-sync-status'));
    await tester.pumpAndSettle();
    // The panel's header.
    Finder inPanel(String text) => find.descendant(of: key('sync-panel'), matching: find.text(text));
    expect(inPanel('2 changes not uploaded'), findsOneWidget);
    expect(find.text('GitHub › octo/notes · main'), findsOneWidget);
    expect(find.textContaining('“Plans” was deleted on iPad'), findsOneWidget);
    expect(find.descendant(of: key('sync-uploads'), matching: find.text('2')), findsOneWidget);
    expect(find.descendant(of: key('sync-encryption'), matching: find.text('Off')), findsOneWidget);

    // Its pages: the next one in place of the overview.
    await tester.tap(key('sync-uploads'));
    await tester.pumpAndSettle();
    expect(key('sync-panel'), findsNothing);
    expect(key('sync-uploads-page'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('2 saved changes not uploaded yet'), findsNothing, reason: 'the files say it');
    expect(find.text('Draft.md'), findsOneWidget);
    expect(find.text('Ideas.md'), findsOneWidget);
    await tester.tap(key('panel-back'));
    await tester.pumpAndSettle();
    await tester.tap(key('sync-history'));
    await tester.pumpAndSettle();
    expect(find.text('Edit Plans'), findsOneWidget);
    expect(find.text('iPad · 1 hour ago'), findsOneWidget);
    await tester.tap(key('panel-back'));
    await tester.pumpAndSettle();

    await tester.tap(key('git-sync-now'));
    await tester.tap(key('sync-notice-dismiss-7'));
    await tester.tap(key('sync-notices-clear'));
    await tester.pumpAndSettle();
    expect(sync.calls, ['syncNow', 'dismiss 7', 'dismissAll']);

    // The panel follows the state: busy, no Sync Now.
    sync.state = state(phase: SyncPhase.uploading);
    await tester.pump();
    await tester.pump();
    expect(inPanel('Uploading…'), findsOneWidget);
    await tester.tap(key('git-sync-now'), warnIfMissed: false);
    expect(sync.calls.where((c) => c == 'syncNow'), hasLength(1));
    sync.state = state(lastSync: DateTime.now());
    await tester.pumpAndSettle();
    expect(find.descendant(of: key('sync-uploads'), matching: find.text('None')), findsOneWidget);
    await tester.tap(key('sync-uploads'));
    await tester.pumpAndSettle();
    expect(find.text('Everything is uploaded.'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a rewritten history: the attention row, then Reset (confirmed) or Merge Anyway', (
    tester,
  ) async {
    final sync = FakeSync(state(problem: const SyncRemoteRewritten()));
    await pumpGit(tester, sync);
    expect(
      find.descendant(
        of: key('git-attention'),
        matching: find.text('The repository’s history was rewritten'),
      ),
      findsOneWidget,
      reason: 'the row',
    );
    await tester.tap(key('git-attention'));
    await tester.pumpAndSettle();
    expect(key('sync-problem'), findsOneWidget);
    await tester.tap(key('sync-merge-anyway'));
    await tester.pumpAndSettle();
    await tester.tap(key('sync-reset'));
    await tester.pumpAndSettle();
    expect(find.text('Reset to the remote?'), findsOneWidget, reason: 'confirmed in place');
    await tester.tap(key('sync-reset-cancel'));
    await tester.pumpAndSettle();
    expect(sync.calls, ['merge'], reason: 'not reset');
    await tester.tap(key('sync-reset'));
    await tester.pumpAndSettle();
    await tester.tap(key('sync-reset-confirm'));
    await tester.pumpAndSettle();
    expect(sync.calls, ['merge', 'reset']);

    sync.state = state(
      conflicts: const [
        ConflictItem(copyPath: 'Plans (iPad).md', notePath: 'Plans.md', device: 'iPad', date: ''),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.text('Changed here and on iPad'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('notes that would lose their encryption: Keep Encrypted or Upload Readable', (tester) async {
    final sync = FakeSync(state(encrypted: true, problem: const SyncEncryptionLost('Diary.md')));
    await pumpGit(tester, sync);
    await tester.tap(key('git-attention'));
    await tester.pumpAndSettle();
    await tester.tap(key('sync-keep-encryption'));
    await tester.pumpAndSettle();
    expect(sync.calls, ['keep encryption']);
    await tester.tap(key('sync-allow-plain'));
    await tester.pumpAndSettle();
    expect(sync.calls, ['keep encryption', 'allow unencrypted']);
    await closeApp(tester);
  });

  testWidgets('a refused token: state, reason and way out in one card, said once', (tester) async {
    final accounts = GitAccountStore.memory();
    final account = await accounts.save(host: 'github.com', username: 'octo', token: 'old', login: 'octo');
    final refused = settings.copyWith(accountId: account.id);
    final last = DateTime.now().subtract(const Duration(hours: 2));
    final sync = FakeSync(
      state(problem: const SyncAuthFailed(), settings: refused, lastSync: last, unpushed: 3),
    );
    await pumpNoteDuo(
      tester,
      FakeVaultHost(),
      MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      sync: sync,
      accounts: accounts,
    );
    await openPanel(tester);
    Finder inCard(Finder what) => find.descendant(of: key('sync-card'), matching: what);
    expect(inCard(find.text('The token was refused')), findsOneWidget);
    expect(
      find.descendant(of: key('sync-panel'), matching: find.text('The token was refused')),
      findsOneWidget,
    );
    expect(inCard(find.text('Last synced 2 hours ago · 3 changes wait')), findsOneWidget);
    expect(inCard(find.textContaining('Your notes are safe here')), findsOneWidget);
    expect(inCard(find.text('Update Token…')), findsOneWidget);

    await tester.tap(find.text('Try Again'));
    await tester.pumpAndSettle();
    expect(sync.calls, ['syncNow']);
    final card = tester.getSize(key('sync-card'));
    sync.state = state(
      phase: SyncPhase.checking,
      problem: const SyncAuthFailed(),
      settings: refused,
      lastSync: last,
      unpushed: 3,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getSize(key('sync-card')), card, reason: 'nothing moves while it tries');
    await closeApp(tester);
  });

  testWidgets('waiting for Wi-Fi: Sync on Cellular turns the setting on and syncs', (tester) async {
    final sync = FakeSync(
      state(problem: const SyncWaitingForWifi(), settings: settings.copyWith(syncOnCellular: false)),
    );
    await pumpGit(tester, sync);
    await openPanel(tester);
    expect(key('git-attention'), findsNothing, reason: 'it resumes on its own');
    await tester.tap(key('sync-use-cellular'));
    await tester.pumpAndSettle();
    expect(sync.calls, ['settings cellular=true', 'syncNow']);
    await closeApp(tester);
  });

  testWidgets('leaving the app pushes; coming back makes it active', (tester) async {
    final sync = FakeSync(state());
    await pumpGit(tester, sync);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(sync.calls, ['push', 'active true']);
    await closeApp(tester);
  });

  test('a locked phone and an encrypted vault: no push until it opens again', () async {
    final tasks = RecordingTasks()..readable = false;
    final sync = FakeSync(state(encrypted: true));
    await pushBeforeBackground(sync, tasks);
    expect(sync.calls, ['active false']);
    expect(tasks.names, isEmpty);
    tasks.readable = true;
    await pushBeforeBackground(sync, tasks);
    expect(sync.calls.last, 'push');
    expect(tasks.names, ['Git sync']);
  });
}

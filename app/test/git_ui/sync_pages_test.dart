import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';
import 'package:sync/sync.dart';

import '../bootstrap/support.dart';
import 'fake_sync.dart';
import 'git_setup_test.dart' show FakeSignIn;

// The sync panel's pages (Account and Options, internal 423), Settings' Git Sync (the panel's
// pages), and Settings › Git Accounts.

Future<void> pumpGit(WidgetTester tester, FakeSync sync, {GitAccountStore? accounts}) => pumpNoteDuo(
  tester,
  FakeVaultHost(),
  MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
  sync: sync,
  accounts: accounts,
);

Future<void> tapKey(WidgetTester tester, String k) async {
  // What moves stops first (a sheet grows with its content: the phrase's suggestions), then the
  // scroll gets a frame; else the tap goes where the control was.
  await tester.pumpAndSettle();
  await tester.ensureVisible(key(k));
  await tester.pump();
  await tester.tap(key(k));
  await tester.pumpAndSettle();
}

Future<void> openSettings(WidgetTester tester) async {
  await tapKey(tester, 'open-settings');
}

void main() {
  testWidgets('Options: switches at once, names when the page closes, reset in place', (tester) async {
    final sync = FakeSync(state());
    await pumpGit(tester, sync);
    await tapKey(tester, 'git-sync-status');
    expect(find.descendant(of: key('sync-account'), matching: find.text('None')), findsOneWidget);
    await tapKey(tester, 'sync-account');
    expect(key('git-account-page'), findsOneWidget);
    expect(find.text('GitHub › octo/notes'), findsOneWidget);
    expect(find.text('Branch main'), findsOneWidget);
    await tapKey(tester, 'panel-back');
    await tapKey(tester, 'sync-options');
    expect(key('git-options-page'), findsOneWidget);

    await tapKey(tester, 'git-auto-sync');
    expect(sync.settingsLog.single.autoSync, isFalse);
    await tester.enterText(key('git-author-name'), 'Octo Cat');
    await tester.pump();
    expect(sync.settingsLog, hasLength(1), reason: 'not on every key');

    await tapKey(tester, 'git-reset');
    await tapKey(tester, 'git-reset-cancel');
    await tapKey(tester, 'git-reset');
    await tapKey(tester, 'git-reset-confirm');
    expect(sync.calls, contains('reset'));

    await tapKey(tester, 'panel-back');
    expect(key('sync-panel'), findsOneWidget);
    expect((sync.settingsLog.last.authorName, sync.settingsLog.last.autoSync), ('Octo Cat', false));
    await closeApp(tester);
  });

  testWidgets('a refused token: the card’s button opens the token itself; its back is the panel', (
    tester,
  ) async {
    final accounts = GitAccountStore.memory();
    final account = await accounts.save(host: 'github.com', username: 'octo', token: 'old', login: 'octo');
    accounts.markFailed(account.id);
    final sync = FakeSync(
      state(
        problem: const SyncAuthFailed(),
        settings: settings.copyWith(accountId: account.id),
      ),
    );
    await pumpGit(tester, sync, accounts: accounts);
    await tapKey(tester, 'git-attention');
    expect(key('sync-sign-in'), findsNothing, reason: 'a token, not a sign-in');
    await tapKey(tester, 'sync-open-account');
    expect(find.text('Update the Token'), findsOneWidget);
    await tapKey(tester, 'panel-back');
    expect(key('sync-panel'), findsOneWidget);
    await tapKey(tester, 'sync-account');
    expect(find.text('octo · github.com'), findsOneWidget, reason: 'the account picked');
    await tapKey(tester, 'git-update-token');
    await tapKey(tester, 'panel-back');
    expect(key('git-account-page'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a refused sign-in: Connect Again opens the sign-in; its back is the panel', (tester) async {
    final accounts = GitAccountStore.memory();
    final account = await accounts.saveSignedIn(
      host: 'github.com',
      login: 'octo',
      tokens: const OAuthTokens(access: 'ghu_1'),
    );
    final sync = FakeSync(
      state(
        problem: const SyncAuthFailed(),
        settings: settings.copyWith(accountId: account.id),
      ),
    );
    await pumpNoteDuo(
      tester,
      FakeVaultHost(),
      MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      sync: sync,
      accounts: accounts,
      signIn: FakeSignIn(),
    );
    await tapKey(tester, 'git-attention');
    expect(find.descendant(of: key('sync-account'), matching: find.text('octo')), findsOneWidget);
    await tester.tap(key('sync-sign-in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('WDJB-MJHT'), findsOneWidget, reason: 'the code, at once');
    await tester.tap(key('panel-back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(key('sync-panel'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('Settings: Git Sync is the Sync panel; Git Accounts lists, renews and removes', (tester) async {
    final accounts = GitAccountStore.memory();
    final account = await accounts.save(host: 'github.com', username: 'octo', token: 't', login: 'octo');
    accounts.markFailed(account.id);
    await pumpGit(tester, FakeSync(state(lastSync: DateTime.now())), accounts: accounts);
    await openSettings(tester);
    expect(find.text('Synced just now'), findsOneWidget);
    await tapKey(tester, 'settings-git');
    expect(key('sync-panel'), findsOneWidget);
    await tapKey(tester, 'sync-options');
    expect(key('git-options-page'), findsOneWidget);
    expect(find.text('Options'), findsOneWidget, reason: 'one title, in the bar');
    expect(key('panel-back'), findsNothing, reason: 'one way back');
    await tapKey(tester, 'settings-back');
    expect(key('git-options-page'), findsNothing);
    expect(key('sync-panel'), findsOneWidget, reason: 'back one page, not out of Git Sync');
    expect(find.text('Sync'), findsOneWidget);
    await tapKey(tester, 'settings-back');

    await tapKey(tester, 'settings-git-accounts');
    expect(find.text('Refused by github.com. Update the token.'), findsOneWidget);
    await tapKey(tester, 'git-account-renew-${account.id}');
    expect(find.text('Update the Token'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape); // as the bar's ‹
    await tester.pumpAndSettle();
    expect(find.text('Update the Token'), findsNothing);
    await tapKey(tester, 'git-account-remove-${account.id}');
    expect(accounts.accounts, hasLength(1), reason: 'confirmed first');
    await tapKey(tester, 'git-account-remove-confirm');
    expect(accounts.accounts, isEmpty);
    expect(find.textContaining('No accounts yet'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a window: an inner page’s title and way back are in the page’s bar', (tester) async {
    await pumpNoteDuo(
      tester,
      FakeVaultHost(),
      MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      sync: FakeSync(state(lastSync: DateTime.now())),
      size: const Size(1100, 900),
    );
    await tapKey(tester, 'open-settings');
    await tapKey(tester, 'settings-nav-git');
    Finder inBar(Finder what) => find.descendant(of: key('settings-page-title'), matching: what);
    expect(inBar(find.text('Sync')), findsOneWidget);
    expect(key('settings-page-back'), findsNothing);
    await tapKey(tester, 'sync-account');
    expect(inBar(find.text('Account')), findsOneWidget);
    expect(inBar(find.text('Sync')), findsNothing);
    expect(key('panel-back'), findsNothing);
    await tapKey(tester, 'settings-page-back');
    expect(inBar(find.text('Sync')), findsOneWidget);
    expect(key('settings-page-back'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a vault that isn’t a git one: Connect to Git instead', (tester) async {
    await pumpNoteDuo(tester, FakeVaultHost(), MemoryVaultRegistryStore(const VaultList([vaultA], 'a')));
    await openSettings(tester);
    expect(key('settings-git'), findsNothing);
    expect(key('settings-connect-git'), findsOneWidget);
    await closeApp(tester);
  });
}

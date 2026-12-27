// Add Vault › Sync with git: the setup a step at a time (internal 423) on the fake host:
// GitHub (a sign-in, its repositories) or another server (an address, a token added on the
// way), the download and its errors, the summary. The clone itself is tested on real git in
// test/services/git_vault_test.dart.
import 'dart:async';

import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart' show FDeterminateProgress, FButton;
import 'package:note_duo/services/services.dart';
import 'package:sync/sync.dart';

import '../bootstrap/support.dart';
import 'fake_sync.dart' show FakeSync, state;

Finder key(String k) => find.byKey(Key(k));

Future<void> tapKey(WidgetTester tester, String k) async {
  await tester.ensureVisible(key(k));
  await tester.tap(key(k));
  await tester.pumpAndSettle();
}

/// The vault list's Add Vault…, Sync with git: the setup's first step.
Future<void> openSetup(WidgetTester tester) async {
  for (final k in ['open-vaults', 'vault-add', 'vault-kind-git']) {
    await tapKey(tester, k);
  }
  expect(find.text('1 of 4'), findsOneWidget);
}

/// Another server's step, with [address] typed.
Future<void> typeAddress(WidgetTester tester, String address) async {
  await tapKey(tester, 'git-setup-server');
  await tester.enterText(key('git-address'), address);
  await tester.pump();
}

/// GitHub's device flow, approved when the test says.
final class FakeSignIn extends GitHubDeviceFlow {
  FakeSignIn() : super(const GitHubApp(clientId: 'Iv23test'));

  final approved = Completer<OAuthTokens?>();

  @override
  Future<DeviceCode> start() async => DeviceCode(
    deviceCode: 'dev-1',
    userCode: 'WDJB-MJHT',
    verificationUri: Uri.parse('https://github.com/login/device'),
    interval: const Duration(seconds: 5),
    expires: DateTime.now().add(const Duration(minutes: 15)),
  );

  @override
  Future<OAuthTokens?> poll(DeviceCode code, {bool Function()? cancelled}) => approved.future;
}

bool enabled(WidgetTester tester, String k) => tester.widget<FButton>(key(k)).onPress != null;

/// The text in the field keyed [k].
String fieldText(WidgetTester tester, String k) => tester
    .widget<EditableText>(find.descendant(of: key(k), matching: find.byType(EditableText)))
    .controller
    .text;

GitHubRepo repo(String name, {bool private = false, bool push = true}) => GitHubRepo(
  fullName: name,
  cloneUrl: 'https://github.com/$name.git',
  isPrivate: private,
  canPush: push,
  pushedAt: DateTime.now().subtract(const Duration(days: 3)),
);

void main() {
  testWidgets(
    'another server, a public repository: its address, the download, the summary; the vault opens',
    (tester) async {
      final host = FakeVaultHost()
        ..remoteBranches = {
          'main': {'Hello.md': '# Hello'},
          'drafts': {},
        };
      final store = MemoryVaultRegistryStore(const VaultList([vaultA], 'a'));
      await pumpNoteDuo(tester, host, store);
      await openSetup(tester);
      await tapKey(tester, 'git-setup-server');
      expect(find.text('3 of 4'), findsOneWidget);
      expect(enabled(tester, 'git-setup-continue'), isFalse, reason: 'no address yet');
      await tester.enterText(key('git-address'), 'github.com/me/notes');
      await tester.pump();
      await tapKey(tester, 'git-setup-continue');

      final request = host.clones.single;
      expect((request.url, request.branch), ('https://github.com/me/notes', 'main'));
      expect(
        (request.authorName, request.deviceName, request.depth, request.accountId, request.syncOnCellular),
        ('Android phone', 'Android phone', null, null, true),
        reason: 'filled in: no account, the device names the changes',
      );
      expect(store.list.current?.kind, VaultKind.git);
      expect(store.list.current?.name, 'notes');
      expect(find.text('Your vault is ready'), findsOneWidget);
      expect(find.text('4 of 4'), findsOneWidget);
      expect(key('panel-back'), findsNothing, reason: 'done: no way back');
      await tapKey(tester, 'git-setup-finish');
      expect(find.text('Vaults'), findsNothing, reason: 'the panel closed');
      await tapKey(tester, 'vault-color-done'); // no look in the repository: its color is asked
      expect(find.text('Hello', findRichText: true), findsWidgets);
      await closeApp(tester);
    },
  );

  testWidgets('a token added on the way is picked, and names the author', (tester) async {
    final accounts = GitAccountStore.memory();
    final checked = <String>[];
    final host = FakeVaultHost();
    final pages = FakeWebPages();
    await pumpNoteDuo(
      tester,
      host,
      MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      accounts: accounts,
      pages: pages,
      tokenCheck: (host, token) async {
        checked.add('$host $token');
        if (token == 'bad') throw const GitAuthFailed();
        return (login: 'octo', expires: DateTime.utc(2027));
      },
    );
    await openSetup(tester);
    await typeAddress(tester, 'https://github.com/octo/private');
    await tapKey(tester, 'git-add-token');
    expect(fieldText(tester, 'git-token-host'), 'github.com');
    await tapKey(tester, 'git-token-page');
    expect(pages.opened.single.host, 'github.com', reason: 'in the browser');

    await tester.enterText(key('git-token'), 'bad');
    await tester.pump();
    await tapKey(tester, 'git-token-save');
    expect(find.textContaining('refused the token'), findsOneWidget);
    expect(accounts.accounts, isEmpty);

    await tester.enterText(key('git-token'), ' good-token ');
    await tester.pump();
    await tapKey(tester, 'git-token-save');
    expect(checked.last, 'github.com good-token');
    final account = accounts.accounts.single;
    expect((account.login, account.username, account.tokenExpires), ('octo', 'octo', DateTime.utc(2027)));
    expect(await accounts.tokens.token(account.id), 'good-token');
    expect(
      fieldText(tester, 'git-address'),
      'https://github.com/octo/private',
      reason: 'back on the address',
    );
    expect(find.text('octo · github.com'), findsOneWidget, reason: 'picked');

    await tapKey(tester, 'git-setup-continue');
    final request = host.clones.single;
    expect(
      (request.accountId, request.authorName, request.authorEmail),
      (account.id, 'octo', 'octo@users.noreply.github.com'),
    );
    await closeApp(tester);
  });

  testWidgets('a repository that can’t be reached says why; Try Again shows the progress', (tester) async {
    final host = FakeVaultHost()..gitError = const GitRepositoryNotFound();
    await pumpNoteDuo(tester, host, MemoryVaultRegistryStore(const VaultList([vaultA], 'a')));
    await openSetup(tester);
    await typeAddress(tester, 'github.com/me/missing');
    await tapKey(tester, 'git-setup-continue');
    expect(find.textContaining('No repository at that address'), findsOneWidget);
    expect(key('panel-back'), findsOneWidget, reason: 'failed: back to the address');

    host
      ..gitError = null
      ..cloneGate = Completer();
    await tester.tap(key('git-setup-retry'));
    await tester.pump();
    await tester.pump();
    expect(key('git-clone-progress'), findsOneWidget);
    expect(find.text('Downloading 2.0 KB…'), findsOneWidget);
    expect(key('panel-back').hitTestable(), findsNothing, reason: 'not while it downloads');
    host.cloneGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Your vault is ready'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets(
    'GitHub: a code, copied, its page opened; approved, the page closed, its repositories; one the app isn’t on says so',
    (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final signIn = FakeSignIn();
      final accounts = GitAccountStore.memory();
      final host = FakeVaultHost()..gitError = const GitRepositoryNotFound();
      final pages = FakeWebPages();
      await pumpNoteDuo(
        tester,
        host,
        MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
        accounts: accounts,
        signIn: signIn,
        repos: FakeRepoLister([repo('octo/notes')]),
        tokenCheck: (host, token) async => (login: 'octo', expires: null),
        pages: pages,
      );
      await openSetup(tester);
      await tester.tap(key('git-setup-github'));
      await tester.pump();
      await tester.pump();
      expect(find.text('2 of 4'), findsOneWidget);
      expect(find.text('WDJB-MJHT'), findsOneWidget);
      expect(copied, 'WDJB-MJHT');
      await tester.pump(const Duration(seconds: 1)); // the step's transition (the spinner never settles)
      await tester.ensureVisible(key('github-open'));
      await tester.pump(const Duration(milliseconds: 500));
      copied = 'something else';
      await tester.tap(key('github-open'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(pages.opened, [Uri.parse('https://github.com/login/device')]);
      expect(copied, 'WDJB-MJHT', reason: 'there to paste');
      expect(key('github-open'), findsOneWidget, reason: 'the app waits with the code in sight');

      signIn.approved.complete(const OAuthTokens(access: 'ghu_1'));
      await tester.pumpAndSettle();
      final account = accounts.accounts.single;
      expect((account.oauth, account.login), (true, 'octo'));
      expect(find.text('Which repository?'), findsOneWidget);

      await tapKey(tester, 'git-repo-octo/notes');
      expect(find.textContaining('Install its GitHub App'), findsOneWidget);
      expect(key('git-install-app'), findsOneWidget);
      await tapKey(tester, 'panel-back');
      expect(find.text('Which repository?'), findsOneWidget, reason: 'back to the list');
      await tapKey(tester, 'panel-back');
      expect(key('git-setup-github'), findsOneWidget, reason: 'then the start, not the sign-in');
      await closeApp(tester);
    },
  );

  testWidgets('the OAuth App: every repository, searched, picked, downloaded with that account', (
    tester,
  ) async {
    final signIn = FakeSignIn();
    final accounts = GitAccountStore.memory();
    final tokens = <String>[];
    final host = FakeVaultHost()
      ..remoteBranches = {
        'trunk': {'a.md': 'x'},
      };
    await pumpNoteDuo(
      tester,
      host,
      MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      accounts: accounts,
      signIn: signIn,
      oauthApp: true,
      repos: FakeRepoLister([repo('octo/notes', private: true), repo('acme/handbook', push: false)], tokens),
      tokenCheck: (host, token) async => (login: 'octo', expires: null),
    );
    await openSetup(tester);
    await tester.tap(key('git-setup-github'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Enter this code on GitHub to connect it.'), findsOneWidget);
    signIn.approved.complete(const OAuthTokens(access: 'gho_1'));
    await tester.pumpAndSettle();

    expect(tokens, ['gho_1']);
    expect(find.text('Private · changed 3 days ago'), findsOneWidget);
    expect(find.text('Read-only · changed 3 days ago'), findsOneWidget);
    expect(key('git-repos-install-app'), findsNothing, reason: 'an OAuth App isn’t installed');
    await tester.enterText(key('git-repo-search'), 'hand');
    await tester.pump();
    expect(key('git-repo-octo/notes'), findsNothing);
    await tester.enterText(key('git-repo-search'), '');
    await tester.pump();
    await tapKey(tester, 'git-repo-octo/notes');

    final request = host.clones.single;
    expect(
      (request.url, request.branch, request.accountId, request.authorName),
      ('https://github.com/octo/notes.git', 'trunk', accounts.accounts.single.id, 'octo'),
      reason: 'the default branch, the account that listed it',
    );
    expect(find.text('octo/notes'), findsOneWidget, reason: 'in the summary');
    await closeApp(tester);
  });

  testWidgets('a GitHub account already there: straight to its repositories; or an address', (tester) async {
    final accounts = GitAccountStore.memory();
    await accounts.saveSignedIn(
      host: 'github.com',
      login: 'octo',
      tokens: const OAuthTokens(access: 'ghu_1'),
    );
    await pumpNoteDuo(
      tester,
      FakeVaultHost(),
      MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      accounts: accounts,
      signIn: FakeSignIn(),
      repos: const FakeRepoLister([]),
    );
    await openSetup(tester);
    await tapKey(tester, 'git-setup-github');
    expect(find.text('3 of 4'), findsOneWidget);
    expect(find.text('No repositories'), findsOneWidget);
    expect(key('git-repos-install-app'), findsOneWidget);
    await tapKey(tester, 'git-setup-type-address');
    expect(key('git-address'), findsOneWidget);
    expect(find.text('octo · github.com'), findsOneWidget, reason: 'the account kept');
    await tapKey(tester, 'panel-back');
    await tapKey(tester, 'panel-back');
    await tapKey(tester, 'panel-back');
    expect(key('vault-kinds'), findsOneWidget, reason: 'the first step’s back: the kinds');
    await closeApp(tester);
  });

  testWidgets('without the app set up, GitHub asks for a token', (tester) async {
    await pumpNoteDuo(tester, FakeVaultHost(), MemoryVaultRegistryStore(const VaultList([vaultA], 'a')));
    await openSetup(tester);
    await tapKey(tester, 'git-setup-github');
    expect(key('git-token'), findsOneWidget);
    expect(fieldText(tester, 'git-token-host'), 'github.com');
    await closeApp(tester);
  });

  testWidgets('the last step shows the first upload; Done stays where it is', (tester) async {
    final sync = FakeSync(state());
    await pumpNoteDuo(
      tester,
      FakeVaultHost(),
      MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      sync: sync,
    );
    await openSetup(tester);
    await typeAddress(tester, 'github.com/me/notes');
    await tapKey(tester, 'git-setup-continue');
    final done = tester.getRect(key('git-setup-finish'));
    expect(find.byType(FDeterminateProgress).hitTestable(), findsNothing);

    sync.state = state(
      phase: SyncPhase.uploading,
      progress: const GitProgress(GitPhase.uploading, completed: 1000000, total: 4000000),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final bar = find.descendant(of: key('git-setup-transfer'), matching: find.byType(FDeterminateProgress));
    expect(tester.widget<FDeterminateProgress>(bar).value, 0.25);
    expect(
      find.descendant(of: key('git-setup-transfer'), matching: find.text('Uploading 1.0 MB of 4.0 MB…')),
      findsOneWidget,
    );
    expect(tester.getRect(key('git-setup-finish')), done);
    sync.state = state();
    await tester.pumpAndSettle();
    await closeApp(tester);
  });

  testWidgets('an encrypted repository: the last step asks its key first; Later closes', (tester) async {
    final sync = FakeSync(state(problem: const SyncEncryptionLocked(), encrypted: true));
    await pumpNoteDuo(
      tester,
      FakeVaultHost(),
      MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      sync: sync,
    );
    await openSetup(tester);
    await typeAddress(tester, 'github.com/me/secret');
    await tapKey(tester, 'git-setup-continue');
    expect(find.text('This vault is encrypted'), findsOneWidget);
    expect(key('git-setup-finish'), findsNothing);

    sync.state = state(encrypted: true); // unlocked
    await tester.pumpAndSettle();
    expect(find.text('Your vault is ready'), findsOneWidget);
    expect(find.descendant(of: key('git-setup-done'), matching: find.text('On')), findsOneWidget);

    sync.state = state(problem: const SyncEncryptionLocked(), encrypted: true);
    await tester.pumpAndSettle();
    await tapKey(tester, 'git-setup-later');
    expect(find.text('Vaults'), findsNothing, reason: 'closed: Sync asks for the key later');
    await closeApp(tester);
  });
}

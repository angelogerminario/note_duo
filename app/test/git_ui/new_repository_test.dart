// New Repository in the git setup (internal 1170): on GitHub's repositories
// step, a new empty repository (private unless switched off) is made on the account and the
// vault cloned from it; encrypted, a key is chosen first and the request carries it, so the
// first commit is already encrypted (the sync side: packages/sync's local_encryption_test). A
// name GitHub refuses says why on the form. Fake host, fake GitHub.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart' show FButton;
import 'package:note_duo/git_ui/new_repository.dart' show repositoryName;
import 'package:note_duo/services/services.dart';

import '../bootstrap/support.dart';
import 'git_setup_test.dart' show fieldText, key, openSetup, repo, tapKey;

/// GitHub's repositories from memory, and the ones it was asked to make.
final class CreatingLister extends GitHubRepoLister {
  CreatingLister({this.refuse});

  @override
  Future<List<GitHubRepo>> list(String token, {int maxPages = 10}) async => const [];

  /// A reason to refuse every name with.
  final String? refuse;
  final made = <(String token, String name, bool private)>[];

  @override
  Future<GitHubRepo> create(String token, {required String name, bool private = true}) async {
    if (refuse case final reason?) throw GitHubRepoRefused(reason);
    made.add((token, name, private));
    return repo('octo/$name', private: private);
  }
}

/// [tapKey], the page scrolled first and settled (the form is taller than a phone's sheet).
Future<void> _tap(WidgetTester tester, String k) async {
  await tester.ensureVisible(key(k));
  await tester.pumpAndSettle();
  await tapKey(tester, k);
}

Future<GitAccountStore> _signedIn() async {
  final accounts = GitAccountStore.memory();
  await accounts.saveSignedIn(
    host: 'github.com',
    login: 'octo',
    tokens: const OAuthTokens(access: 'ghu_1'),
  );
  return accounts;
}

/// Add Vault › git › GitHub (an account there) › New Repository.
Future<(FakeVaultHost, CreatingLister)> _form(WidgetTester tester, {String? refuse}) async {
  final host = FakeVaultHost();
  final github = CreatingLister(refuse: refuse);
  await pumpNoteDuo(
    tester,
    host,
    MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
    accounts: await _signedIn(),
    repos: github,
  );
  await openSetup(tester);
  await tapKey(tester, 'git-setup-github');
  await tapKey(tester, 'git-repo-new');
  return (host, github);
}

void main() {
  test("a repository's name as GitHub writes it", () {
    expect(repositoryName('My Notes'), 'My-Notes');
    expect(repositoryName('Notes 2026/12'), 'Notes-2026-12');
    expect(repositoryName('  ✨  '), 'Notes');
    expect(repositoryName('.hidden'), 'hidden');
  });

  testWidgets('New Repository: made private on the account, the new vault cloned from it', (tester) async {
    final (host, github) = await _form(tester);
    expect(fieldText(tester, 'new-repo-name'), 'Notes');
    await tester.enterText(key('new-repo-name'), 'My Notes');
    await tester.pump();
    expect(find.text('Created as “My-Notes”.'), findsOneWidget);
    await _tap(tester, 'new-repo-create');
    expect(github.made, [('ghu_1', 'My-Notes', true)]);
    final request = host.clones.single;
    expect(request.url, 'https://github.com/octo/My-Notes.git');
    expect(request.encryptWith, isNull);
    expect(find.text('Your vault is ready'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('Private switched off: a public one', (tester) async {
    final (_, github) = await _form(tester);
    await _tap(tester, 'new-repo-private');
    await _tap(tester, 'new-repo-create');
    expect(github.made.single.$3, isFalse);
    await closeApp(tester);
  });

  testWidgets('a name GitHub refuses: its reason on the form, nothing cloned', (tester) async {
    final (host, _) = await _form(tester, refuse: 'Name already exists on this account.');
    await _tap(tester, 'new-repo-create');
    expect(find.text('Name already exists on this account.'), findsOneWidget);
    expect(key('new-repo-name'), findsOneWidget, reason: 'still on the form');
    expect(host.clones, isEmpty);
    await closeApp(tester);
  });

  testWidgets('encrypted: a key chosen first, kept, and the clone encrypts from the first commit', (
    tester,
  ) async {
    final (host, github) = await _form(tester);
    await _tap(tester, 'new-repo-encrypt');
    await _tap(tester, 'new-repo-create');
    expect(github.made, hasLength(1));
    expect(host.clones, isEmpty, reason: 'the key first');
    await _tap(tester, 'encrypt-new-key');
    final words = [for (var i = 0; i < 24; i++) tester.widget<Text>(key('phrase-word-$i')).data!];
    await _tap(tester, 'encrypt-written-down');
    for (var i = 0; i < 24; i++) {
      if (key('phrase-check-$i').evaluate().isNotEmpty) {
        await tester.enterText(key('phrase-check-$i'), words[i]);
      }
    }
    await tester.pump();
    expect(tester.widget<FButton>(key('encrypt-phrase-checked')).onPress, isNotNull);
    await _tap(tester, 'encrypt-phrase-checked');
    final request = host.clones.single;
    expect(request.encryptWith, isNotNull);
    expect(await host.keys.byFingerprint(request.encryptWith!), isNotNull, reason: 'the key kept');
    expect(find.text('Your vault is ready'), findsOneWidget);

    expect(github.made, hasLength(1), reason: 'one repository');
    await closeApp(tester);
  });
}

// GitHub's page inside the app with the sign-in's code over it (internal 1309): the code and
// Copy in sight, Open in Browser, and the page gone once GitHub has answered.
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/git_ui/github_code_page.dart';
import 'package:note_duo/platform/in_app_browser.dart';
import 'package:note_duo/services/services.dart';
import 'package:sync/sync.dart';

import '../bootstrap/fake_browser.dart';
import '../bootstrap/support.dart';
import 'git_setup_test.dart' show FakeSignIn, key, openSetup, repo;

void main() {
  Future<(FakeSignIn, FakeInAppBrowser, FakeWebPages)> start(WidgetTester tester) async {
    final signIn = FakeSignIn();
    final browser = FakeInAppBrowser();
    final pages = FakeWebPages();
    await pumpNoteDuo(
      tester,
      FakeVaultHost()..gitError = const GitRepositoryNotFound(),
      MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      accounts: GitAccountStore.memory(),
      signIn: signIn,
      repos: FakeRepoLister([repo('octo/notes')]),
      tokenCheck: (host, token) async => (login: 'octo', expires: null),
      pages: pages,
      overrides: [inAppBrowserProvider.overrideWithValue(browser)],
    );
    await openSetup(tester);
    await tester.tap(key('git-setup-github'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(key('github-open'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(key('github-open'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100)); // the page comes in (the spinner never settles)
    }
    return (signIn, browser, pages);
  }

  testWidgets('Open GitHub: its page in the app, the code over it, closed once approved', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final (signIn, browser, pages) = await start(tester);
    expect(key('github-page'), findsOneWidget);
    expect(browser.page!.state.value.page, Uri.parse('https://github.com/login/device'));
    expect(pages.opened, isEmpty, reason: 'not the system’s browser');
    expect(tester.widget<Text>(key('github-page-code')).data, 'WDJB-MJHT');
    expect(browser.stays(Uri.parse('https://github.com/sessions/two-factor')), isTrue);
    expect(browser.stays(Uri.parse('https://example.com/')), isFalse);

    copied = null;
    await tester.tap(key('github-page-copy'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(copied, 'WDJB-MJHT');
    expect(find.text('Copied'), findsOneWidget);

    signIn.approved.complete(const OAuthTokens(access: 'ghu_1'));
    await tester.pumpAndSettle();
    expect(key('github-page'), findsNothing, reason: 'GitHub answered: the page closed');
    expect(browser.page!.disposed, isTrue);
    expect(find.text('Which repository?'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('Open in Browser: the system’s browser has it, the app’s page goes', (tester) async {
    final (_, _, pages) = await start(tester);
    await tester.tap(key('github-page-browser'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(pages.opened, [Uri.parse('https://github.com/login/device')]);
    expect(key('github-page'), findsNothing);
    expect(key('github-open'), findsOneWidget, reason: 'the sign-in still waits');
    await closeApp(tester);
  });

  testWidgets('× closes the page; the sign-in still waits, Open GitHub opens it again', (tester) async {
    final (_, browser, _) = await start(tester);
    final first = browser.page!;
    await tester.tap(key('github-page-close'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(key('github-page'), findsNothing);
    expect(first.disposed, isTrue);
    expect(key('github-open'), findsOneWidget);
    await tester.tap(key('github-open'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(key('github-page'), findsOneWidget);
    expect(browser.page, isNot(same(first)));
    await closeApp(tester);
  });

  test('GitHub’s pages stay; other sites go to the browser', () {
    expect(GitHubCodePage.stays(Uri.parse('https://github.com/login/device')), isTrue);
    expect(GitHubCodePage.stays(Uri.parse('https://gist.github.com/')), isTrue);
    expect(GitHubCodePage.stays(Uri.parse('https://notgithub.com/')), isFalse);
  });
}

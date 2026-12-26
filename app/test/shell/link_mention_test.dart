// "Link" on an unlinked mention (as Obsidian's): the mentioning note's words become a link
// to the open one, through its open document when it has one; then it is a backlink. Words
// in code can't take a link: a dialog says so, nothing changes.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/vault.dart';

import 'support.dart';

void main() {
  final linkButton = find.byKey(const Key('link-mention'));

  Future<void> openLinks(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('toggle-inspector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Links'));
    await tester.pumpAndSettle();
  }

  Future<String> file(WidgetTester tester, String path) => sessionOf(tester).vault.readText(VaultPath(path));

  testWidgets('a mention becomes a link, then a backlink', (tester) async {
    final host = await hostWith({
      'Target.md': 'The target.\n',
      'Mention.md': '# Notes\n\nI talk about Target without a link.\n',
      'Lower.md': 'Then target again.\n',
    });
    await pumpNoteDuo(tester, host, alphaOpen(), size: const Size(1200, 800));
    tabsOf(tester).open(note('Target.md'));
    await tester.pumpAndSettle();
    await openLinks(tester);
    expect(linkButton, findsNWidgets(2));

    await tester.tap(linkButton.first); // Lower, before Mention
    await tester.pumpAndSettle();
    expect(await file(tester, 'Lower.md'), 'Then [[Target|target]] again.\n', reason: 'its words kept');
    await tester.pumpAndSettle();
    await tester.tap(linkButton);
    await tester.pumpAndSettle();
    expect(await file(tester, 'Mention.md'), '# Notes\n\nI talk about [[Target]] without a link.\n');
    await tester.pumpAndSettle();
    expect(find.text('No unlinked mentions'), findsOneWidget);
    expect(find.textContaining('I talk about'), findsOneWidget, reason: 'now a backlink');
    await closeApp(tester);
  });

  testWidgets('a mention in a note open in another tab goes through its document', (tester) async {
    final host = await hostWith({'Target.md': 'The target.\n', 'Mention.md': 'About Target.\n'});
    await pumpNoteDuo(tester, host, alphaOpen(), size: const Size(1200, 800));
    tabsOf(tester).open(note('Mention.md'));
    await tester.pumpAndSettle(); // its document opens, kept while it's in a tab
    tabsOf(tester).open(note('Target.md'), newTab: true);
    await tester.pumpAndSettle();
    expect(sessionOf(tester).documents.openText(VaultPath('Mention.md')), 'About Target.\n');
    await openLinks(tester);
    await tester.tap(linkButton);
    await tester.pumpAndSettle();
    expect(sessionOf(tester).documents.openText(VaultPath('Mention.md')), 'About [[Target]].\n');
    expect(await file(tester, 'Mention.md'), 'About [[Target]].\n', reason: 'and saved');
    await closeApp(tester);
  });

  testWidgets('words in code can\'t take a link: a dialog, nothing changes', (tester) async {
    final host = await hostWith({'Target.md': 'The target.\n', 'Code.md': 'Run `Target` now.\n'});
    await pumpNoteDuo(tester, host, alphaOpen(), size: const Size(1200, 800));
    tabsOf(tester).open(note('Target.md'));
    await tester.pumpAndSettle();
    await openLinks(tester);
    await tester.tap(linkButton);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('link-mention-failed')), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(await file(tester, 'Code.md'), 'Run `Target` now.\n');
    await closeApp(tester);
  });
}

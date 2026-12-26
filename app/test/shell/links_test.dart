// The inspector's Links tab (internal PARITY M22): the notes linking to the open one (a line opens
// its note at the link), those naming it without a link, and those it links to (one not created yet
// is muted; a tap opens or creates it).
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:note_duo/workspace/workspace.dart';

import 'support.dart';

void main() {
  final filler = 'A line.\n\n' * 60;
  final source = '${filler}Points to [[Target]] here.\n';
  final notes = {
    'Target.md': 'See [[Other]], [[Other#Part]] and [[Missing]].\n',
    'Source.md': source,
    'Mention.md': 'I talk about Target without a link.\n',
    'Other.md': 'Other text\n',
  };
  final inspector = find.byKey(const Key('inspector'));

  Future<void> openLinks(WidgetTester tester) => showInspector(tester, panel: 'links');

  testWidgets('backlinks, mentions and outgoing links; a backlink opens its note at the link', (
    tester,
  ) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(400, 800));
    tabsOf(tester).open(note('Target.md'));
    await tester.pumpAndSettle();
    await openLinks(tester);
    expect(find.byKey(const Key('links-panel')), findsOneWidget);
    expect(find.text('Source'), findsOneWidget);
    expect(find.text('Points to Target here.'), findsOneWidget, reason: 'its words, no [[ ]]');
    expect(find.text('Mention'), findsOneWidget);
    expect(find.byKey(const ValueKey('outgoing-Other')), findsOneWidget, reason: 'once for two links');
    expect(find.byKey(const ValueKey('outgoing-Missing')), findsOneWidget);

    await tester.tap(find.textContaining('Points to'));
    await tester.pumpAndSettle();
    expect(inspector, findsNothing, reason: 'the page shows again');
    expect(pageTitle(tester), 'Source');
    final editor = tester.state<NoteEditorState>(find.byType(NoteEditor));
    expect(editor.doc.selection.head, source.indexOf('[[Target]]'));
    expect(find.textContaining('Points to', findRichText: true), findsOneWidget, reason: 'scrolled to it');

    await openLinks(tester);
    expect(find.text('No notes link here'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('outgoing-Target')));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Target');
    await closeApp(tester);
  });

  testWidgets('the tab stays chosen; pages other than notes have no links', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1200, 800));
    tabsOf(tester).open(note('Target.md'));
    await tester.pumpAndSettle();
    await openLinks(tester);
    await tester.tap(find.byKey(const ValueKey('outgoing-Other')));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Other');
    expect(find.text('Target'), findsWidgets, reason: 'Other\'s backlinks, still on Links');
    tabsOf(tester).open(Destination.home);
    await tester.pumpAndSettle();
    expect(find.text('Only notes have an outline and links'), findsOneWidget);
    await closeApp(tester);
  });
}

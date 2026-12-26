// `[[` and `#` suggestions: the vault's notes and tags at the caret, in the slash menu's
// list; choosing one completes the link or the tag.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/view/link_host.dart';
import 'package:note_duo/editor/view/suggestion_menu.dart';
import 'package:vault_index/vault_index.dart' show TagCount;

import 'support.dart';

const note = 'Intro\n\n';

Future<void> settle(WidgetTester t) async {
  await t.pump();
  await t.pump();
}

FakeLinks vaultLinks() => FakeLinks()
  ..notes = const [
    LinkSuggestion('Projects', 'Projects', detail: 'Work'),
    LinkSuggestion('Plans', 'Work/Plans', detail: 'Work'),
  ]
  ..tags = const [LinkSuggestion('#project', 'project', detail: '4'), LinkSuggestion('#people', 'people')];

void main() {
  editorTest('[[ offers notes; Return completes the link', note, links: vaultLinks(), (t, h) async {
    await caretAt(t, h.editor, note.length);
    await typeKeys(t, h.editor, '[[pl');
    await settle(t);
    expect(find.byType(SuggestionMenu), findsOneWidget);
    expect(find.text('Plans'), findsOneWidget);
    expect(find.text('Projects'), findsNothing);
    await send(t, h.editor, insert(h.editor, '\n'));
    await settle(t);
    expect(h.editor.doc.text, startsWith('Intro\n\n[[Work/Plans]]'));
    expect(h.editor.doc.selection.head, 'Intro\n\n[[Work/Plans]]'.length);
    expect(find.byType(SuggestionMenu), findsNothing);
  });

  editorTest('# offers tags; a tap completes the tag', note, links: vaultLinks(), (t, h) async {
    await caretAt(t, h.editor, note.length);
    await typeKeys(t, h.editor, 'a #pro');
    await settle(t);
    await t.tap(find.text('#project'));
    await settle(t);
    expect(h.editor.doc.text, 'Intro\n\na #project ');
  });

  editorTest('arrows move through notes', note, links: vaultLinks(), (t, h) async {
    await caretAt(t, h.editor, note.length);
    await typeKeys(t, h.editor, '[[');
    await settle(t);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await settle(t);
    expect(h.editor.doc.text, startsWith('Intro\n\n[[Work/Plans]]'));
  }, platform: TargetPlatform.macOS);

  test('tags: containing the query, prefixes first, then the most used', () {
    const tags = [TagCount('area/project', 9), TagCount('project', 2), TagCount('pro', 5), TagCount('x', 1)];
    expect(rankTags(tags, 'pro').map((t) => t.tag), ['pro', 'project', 'area/project']);
    expect(rankTags(tags, '').map((t) => t.tag), ['area/project', 'pro', 'project', 'x']);
    expect(rankTags(tags, 'PRO', limit: 1).map((t) => t.tag), ['pro']);
  });
}

// The outline (internal PARITY M23): the open note's headings, the levels slider's cut, the
// heading the caret is under, and a tap that jumps the note there.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/editor/model/editor_doc.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:note_duo/features/outline/outline.dart';

import '../../editor/support.dart';

final filler = 'A paragraph line.\n\n' * 40;
final long = '# Top\n\n$filler## Middle **bold**\n\n$filler### Deep [[Plan|the plan]]\n\n$filler## Last\n';

void main() {
  test('headings come from the blocks, in plain text, with where they start', () {
    final headings = outlineOf(EditorDoc(long));
    expect(
      [for (final h in headings) (h.level, h.text)],
      [(1, 'Top'), (2, 'Middle bold'), (3, 'Deep the plan'), (2, 'Last')],
    );
    expect(headings[1].offset, long.indexOf('## Middle'));
  });

  test('the levels cut counts from the note\'s top level; the current is the last one above', () {
    const headings = <OutlineHeading>[
      (level: 2, text: 'A', offset: 0),
      (level: 3, text: 'B', offset: 10),
      (level: 4, text: 'C', offset: 20),
      (level: 2, text: 'D', offset: 30),
    ];
    final all = outlineView(headings, depth: OutlineDepth.all, caret: 25);
    expect((all.levels, all.top, all.current), (3, 2, 2));
    final one = outlineView(headings, depth: 1, caret: 25);
    expect([for (final h in one.shown) h.text], ['A', 'D']);
    expect(one.current, 0, reason: 'C is hidden: A is the one shown above the caret');
    expect(outlineView(headings, depth: 6, caret: 0).current, 0);
    expect(outlineView(const [], depth: 6, caret: 0).levels, 0);
  });

  editorTest('a tap on a heading puts the caret there and scrolls the note to it', long, (t, h) async {
    unawaited(
      openPanel<void>(
        t.element(find.byType(NoteEditor)),
        title: 'Outline',
        (_) => SizedBox(width: 300, child: OutlinePanel(document: h.document)),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('outline-panel')), findsOneWidget);
    expect(find.byKey(const Key('outline-levels')), findsOneWidget);
    expect(h.scroll.offset, 0);
    await t.tap(find.text('Deep the plan'));
    await t.pumpAndSettle();
    expect(h.document.doc.selection.head, long.indexOf('### Deep'));
    expect(h.scroll.offset, greaterThan(0));
    final heading = t.getRect(find.text('Deep the plan', findRichText: true).first);
    expect(heading.top, lessThan(200), reason: 'near the top of the page');
  });

  editorTest('Levels: the slider keeps the top levels only', long, (t, h) async {
    unawaited(
      openPanel<void>(
        t.element(find.byType(NoteEditor)),
        title: 'Outline',
        (_) => SizedBox(width: 300, child: OutlinePanel(document: h.document)),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Deep the plan'), findsOneWidget);
    // A tap at the slider's start: one level.
    final slider = t.getRect(find.byKey(const Key('outline-levels')));
    await t.tapAt(Offset(slider.left + 4, slider.center.dy));
    await t.pumpAndSettle();
    Finder inPanel(String text) =>
        find.descendant(of: find.byKey(const Key('outline-panel')), matching: find.text(text));
    expect(inPanel('1 of 3'), findsOneWidget);
    expect(inPanel('Top'), findsOneWidget);
    expect(inPanel('Middle bold'), findsNothing);
    expect(inPanel('Deep the plan'), findsNothing);
  });

  editorTest('typing above the headings keeps the rows, and a tap still finds its heading', long, (
    t,
    h,
  ) async {
    unawaited(
      openPanel<void>(
        t.element(find.byType(NoteEditor)),
        title: 'Outline',
        (_) => SizedBox(width: 300, child: OutlinePanel(document: h.document)),
      ),
    );
    await t.pumpAndSettle();
    final row = t.widget(find.text('Last'));
    final editor = t.state<NoteEditorState>(find.byType(NoteEditor))..select(const TextSel.collapsed(9));
    await t.pumpAndSettle();
    editor.commands.replaceSelection('x');
    await t.pump();
    editor.commands.replaceSelection('y');
    await t.pumpAndSettle();
    expect(t.widget(find.text('Last')), same(row), reason: 'nothing to draw again');
    await t.tap(find.text('Last'));
    await t.pumpAndSettle();
    expect(h.document.doc.selection.head, long.indexOf('## Last') + 2);
  });
}

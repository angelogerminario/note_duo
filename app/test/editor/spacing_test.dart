// The page's vertical rhythm: an empty line keeps its height as the caret comes in, every card has
// the same gap however it was typed, and what isn't laid out yet is estimated at its real height.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/list_places.dart';
import 'package:note_duo/editor/view/block_extent.dart';
import 'package:note_duo/editor/view/block_indent.dart';
import 'package:note_duo/editor/view/block_line.dart';
import 'package:note_duo/editor/view/block_spacing.dart';
import 'package:note_duo/editor/view/callout_view.dart';
import 'package:note_duo/editor/view/note_editor.dart';

import 'support.dart';

/// Each drawn block's place, by its index.
Map<int, Rect> _places(WidgetTester t, NoteEditorState e) {
  final index = {for (final (i, b) in e.doc.blocks.indexed) b.id: i};
  return {
    for (final el in find.byType(BlockLine).evaluate())
      index[(el.widget as BlockLine).block.id]!: t.getRect(find.byWidget(el.widget)),
  };
}

BlockSpacing _spacing(NoteEditorState e) => BlockSpacing(
  e.doc.blocks,
  e.styles,
  TextScaler.noScaling,
  hidden: const {},
  cards: calloutCards(e.doc.blocks, hidden: const {}),
);

void main() {
  const note =
      '# Title\n\nText\n\n\nMore\n## Close\nbody\n- item\n\n> quoted\n>\n> again\n\n'
      '> [!note] Card\n> in it\n>\n> more\n\n```\ncode\n```\n\n%% gone %%\n\nEnd\n';

  editorTest('the caret moves no line that is empty', note, (t, h) async {
    final e = h.editor;
    // The whole note in view: the caret scrolls nothing.
    t.view.physicalSize = const Size(2400, 6000);
    addTearDown(t.view.resetPhysicalSize);
    await caretAt(t, e, note.indexOf('End'));
    final before = _places(t, e);
    final text = before[2]!.height;
    var empty = 0;
    for (final (i, b) in e.doc.blocks.indexed) {
      if (b.fieldText.trim().isNotEmpty || !before.containsKey(i) || i == e.doc.blocks.length - 1) continue;
      empty++;
      expect(before[i]!.height, lessThan(text), reason: 'block $i');
      await caretAt(t, e, b.contentStart);
      expect(_places(t, e), before, reason: 'the caret in block $i');
      await caretAt(t, e, note.indexOf('End'));
    }
    expect(empty, greaterThan(6));
    // Typing on one makes it a line of text.
    final gap = e.doc.blocks[4];
    await caretAt(t, e, gap.contentStart);
    await typeKeys(t, e, 'x');
    expect(_places(t, e)[4]!.height, text);
  });

  editorTest('a line not laid out is estimated at the height it has', note, (t, h) async {
    final e = h.editor;
    // The whole note in view: the caret scrolls nothing.
    t.view.physicalSize = const Size(2400, 6000);
    addTearDown(t.view.resetPhysicalSize);
    await caretAt(t, e, note.indexOf('End'));
    final places = _places(t, e),
        spacing = _spacing(e),
        gutters = ListGutters(e.styles, TextScaler.noScaling);
    final cards = calloutCards(e.doc.blocks, hidden: const {});
    for (final MapEntry(key: i, value: rect) in places.entries) {
      final b = e.doc.blocks[i];
      if (b.fieldText.startsWith('```')) continue; // its fences are hidden: close, not exact
      final guess = estimateBlockExtent(
        b,
        rect.width,
        e.styles,
        TextScaler.noScaling,
        indent: gutters.of(b.block, e.doc.listPlaces[i]),
        callout: cards[i],
        space: spacing.of(i),
      );
      expect(guess, moreOrLessEquals(rect.height, epsilon: 1.01), reason: 'block $i: ${b.fieldText}');
    }
  });

  const tight = 'a\n```\nx\n```\nb\n> [!note] C\n> d\ne\n## H\nf\n';
  const airy = 'a\n\n```\nx\n```\n\nb\n\n> [!note] C\n> d\n\ne\n\n## H\nf\n';
  final heights = <double>[];
  for (final (name, text) in [('right against its lines', tight), ('with empty lines', airy)]) {
    editorTest('a card and a heading typed $name', text, (t, h) async {
      final e = h.editor;
      await caretAt(t, e, text.length - 2);
      final places = _places(t, e);
      heights.add(places[e.doc.blockIndexAt(text.length - 2)]!.top - places[0]!.top);
      if (heights.length == 2) expect(heights.first, moreOrLessEquals(heights.last, epsilon: 1));
    });
  }
}

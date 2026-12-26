// The ⋯ of a callout, code, a formula, an embed: every one can be taken out of the note again;
// and tasks' boxes keep apart.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart' show FCheckbox;
import 'package:note_duo/editor/view/block_line.dart';
import 'package:note_duo/editor/view/callout_view.dart';

import 'support.dart';

final more = find.byKey(const ValueKey('element-more'));

Future<void> choose(WidgetTester t, String key) async {
  await t.pumpAndSettle();
  await t.tap(find.byKey(Key(key)));
  await t.pumpAndSettle();
}

void main() {
  const callout = 'Intro\n\n> [!tip]- Title\n> Body\n\nAfter\n';
  editorTest('a callout’s ⋯ takes it away and keeps its text; the caret stays on its words', callout, (
    t,
    h,
  ) async {
    await caretAt(t, h.editor, callout.indexOf('After') + 2);
    expect(more, findsOneWidget);
    final button = t.getRect(more);
    expect(button.width, greaterThanOrEqualTo(44));
    expect(button.overlaps(t.getRect(find.byType(FoldChevron))), isFalse);
    await t.tap(more);
    await choose(t, 'element-unwrap');
    const plain = 'Intro\n\nTitle\nBody\n\nAfter\n';
    expect(h.editor.doc.text, plain);
    expect(h.editor.doc.selection.head, plain.indexOf('After') + 2);
    expect(more, findsNothing);
    h.editor.document.undo();
    await t.pump();
    expect(h.editor.doc.text, callout);
  });

  editorTest('its type changes from the same menu', callout, (t, h) async {
    await t.tap(more);
    await t.pumpAndSettle();
    await t.tap(find.text('Change Type'));
    await t.pumpAndSettle();
    await t.tap(find.text('Warning'));
    await t.pumpAndSettle();
    expect(h.editor.doc.text, callout.replaceFirst('tip', 'warning'));
  });

  const nested = '> [!note] Outer\n> a\n> > [!tip] Inner\n> > b\n';
  editorTest('a callout in a callout has its own', nested, (t, h) async {
    expect(more, findsNWidgets(2));
    await t.tap(more.last);
    await choose(t, 'element-delete');
    expect(h.editor.doc.text, '> [!note] Outer\n> a\n');
  });

  const code = 'a\n\n```\nx = 1\n```\n\nb\n';
  editorTest('code: its fences go, or all of it', code, (t, h) async {
    await t.tap(more);
    await choose(t, 'element-unwrap');
    expect(h.editor.doc.text, 'a\n\nx = 1\n\nb\n');
    h.editor.document.undo();
    await t.pumpAndSettle();
    await t.tap(more);
    await choose(t, 'element-delete');
    expect(h.editor.doc.text, 'a\n\nb\n');
  });

  const drawn = 'a\n\n\$\$\nx^2\n\$\$\n\nmid\n\n![[pic.png]]\n\nb\n';
  editorTest('a formula and an embed have theirs with the caret in them', drawn, (t, h) async {
    expect(more, findsNothing);
    await caretAt(t, h.editor, drawn.indexOf('pic'));
    await t.tap(more);
    await choose(t, 'element-delete');
    expect(h.editor.doc.text, drawn.replaceFirst('![[pic.png]]\n\n', ''));
    await caretAt(t, h.editor, drawn.indexOf('x^2'));
    await t.tap(more);
    await choose(t, 'element-delete');
    expect(h.editor.doc.text, 'a\n\nmid\n\nb\n');
  });

  const tasks = '- [ ] one\n- [x] two\n  - [ ] three\n\n> - [ ] four\n> - [ ] five\n';
  editorTest('the boxes of tasks on lines after one another keep apart', tasks, (t, h) async {
    final boxes = [for (final el in find.byType(FCheckbox).evaluate()) t.getRect(find.byWidget(el.widget))];
    expect(boxes, hasLength(5));
    for (final (a, b) in [(0, 1), (1, 2), (3, 4)]) {
      expect(boxes[b].top - boxes[a].bottom, greaterThanOrEqualTo(boxes[a].height / 2), reason: '$a and $b');
    }
    // The caret coming in moves nothing.
    final lines = [for (final el in find.byType(BlockLine).evaluate()) t.getRect(find.byWidget(el.widget))];
    await caretAt(t, h.editor, tasks.indexOf('two'));
    expect([for (final el in find.byType(BlockLine).evaluate()) t.getRect(find.byWidget(el.widget))], lines);
  });
}

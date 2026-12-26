// Block formulas away from the caret: one that fits is drawn, one far too wide for the page is a
// card that opens it large, with a way to its source. Mock notes only.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../layout_rules.dart';
import 'support.dart';

final wide = [for (var i = 1; i < 40; i++) 'a_{$i}'].join(' + ');
final note = 'Top\n\n\$\$\nx = 1\n\$\$\n\n\$\$\n$wide\n\$\$\n\nEnd\n';
final card = find.byKey(const Key('formula-large'));
final shown = find.byKey(const Key('formula-shown'));

void main() {
  editorTest('a formula too wide opens large; × closes it, the caret nowhere near it', note, (t, h) async {
    expect(card.hitTestable(), findsOneWidget, reason: 'only the wide one is a card');
    expect(t.getSize(card.hitTestable()).width, lessThanOrEqualTo(800));
    expect(t.getSize(card.hitTestable()).height, greaterThanOrEqualTo(44));
    await t.tap(card.hitTestable());
    await t.pumpAndSettle();
    expect(shown, findsOneWidget);
    expect(h.editor.hasFocus, isFalse, reason: 'a look, not an edit');
    expectHittable(t, find.byKey(const Key('formula-close')));
    await t.tap(find.byKey(const Key('formula-close')));
    await t.pumpAndSettle();
    expect(shown, findsNothing);
    expect(h.editor.doc.text, note);
  }, platform: TargetPlatform.iOS);

  editorTest('Edit goes to its source; Escape closes it on a computer', note, (t, h) async {
    await t.tap(card.hitTestable());
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(shown, findsNothing);
    await t.tap(card.hitTestable());
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('formula-edit')));
    await t.pumpAndSettle();
    expect(shown, findsNothing);
    expect(h.editor.hasFocus, isTrue);
    expect(h.editor.doc.selection.head, note.indexOf(wide), reason: 'past the \$\$');
  }, platform: TargetPlatform.macOS);

  editorTest('read only: no Edit', note, readOnly: true, (t, h) async {
    await t.tap(card.hitTestable());
    await t.pumpAndSettle();
    expect(shown, findsOneWidget);
    expect(find.byKey(const Key('formula-edit')), findsNothing);
  }, platform: TargetPlatform.iOS);
}

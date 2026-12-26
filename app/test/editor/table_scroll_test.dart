// A table wider than the note scrolls sideways: by a swipe, a wheel with Shift, a sideways
// wheel, the scrollbar on a computer; it follows the caret; its handles stay in view. Mock
// notes only.
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// Eight columns of long words: wider than the test's 800 wide note, however they wrap.
final wide = [
  'Top',
  '',
  '| ${[for (var i = 0; i < 8; i++) 'Head$i'].join(' | ')} |',
  '|${' --- |' * 8}',
  '| ${[for (var i = 0; i < 8; i++) 'Unbreakablewordnumber$i'].join(' | ')} |',
  '',
  'End',
  '',
].join('\n');

const narrow = 'Top\n\n| A | B |\n| --- | --- |\n| 1 | 2 |\n\nEnd\n';

final scroller = find.descendant(
  of: find.byKey(const ValueKey('table-scroll')),
  matching: find.byType(Scrollable),
);
final card = find
    .ancestor(of: find.byKey(const ValueKey('table-scroll')), matching: find.byType(DecoratedBox))
    .first;

ScrollPosition position(WidgetTester t) => t.state<ScrollableState>(scroller).position;

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.pump();
  }
}

Future<void> wheel(WidgetTester t, Offset delta) async {
  final at = t.getCenter(find.text('Unbreakablewordnumber1', findRichText: true));
  final pointer = TestPointer(1, PointerDeviceKind.mouse);
  await t.sendEventToBinding(pointer.hover(at));
  await t.sendEventToBinding(pointer.scroll(delta));
  await settle(t);
}

void main() {
  editorTest('a table that fits doesn’t scroll and spans the note, as before', narrow, (t, h) async {
    expect(position(t).maxScrollExtent, 0);
    expect(t.getSize(find.byType(Table)).width, closeTo(t.getSize(card).width, 1));
  });

  editorTest('a wide table is as wide as its words need; a swipe moves it sideways', wide, (t, h) async {
    expect(position(t).maxScrollExtent, greaterThan(0));
    expect(t.getSize(find.byType(Table)).width, greaterThan(t.getSize(card).width));
    expect(t.getRect(card).right, lessThanOrEqualTo(800), reason: 'its card stays in the note');
    await t.drag(find.text('Unbreakablewordnumber1', findRichText: true), const Offset(-300, 0));
    await settle(t);
    expect(position(t).pixels, greaterThan(100));
    expect(h.scroll.offset, 0, reason: 'the note didn’t move');
  }, platform: TargetPlatform.iOS);

  editorTest('on a computer: Shift + wheel and a sideways wheel move it, a plain wheel doesn’t', wide, (
    t,
    h,
  ) async {
    await wheel(t, const Offset(0, 120));
    expect(position(t).pixels, 0, reason: 'a plain wheel is the note’s');
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await wheel(t, const Offset(0, 120));
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(position(t).pixels, 120);
    await wheel(t, const Offset(80, 0));
    expect(position(t).pixels, 200);
    await wheel(t, const Offset(-500, 0));
    expect(position(t).pixels, 0);
  }, platform: TargetPlatform.macOS);

  editorTest('on a computer its scrollbar shows and a mouse drags it', wide, (t, h) async {
    final bar = find.descendant(of: card, matching: find.byType(RawScrollbar));
    expect(bar, findsOneWidget);
    expect(t.widget<RawScrollbar>(bar).thumbVisibility, isTrue);
    await t.pump(const Duration(milliseconds: 400)); // the thumb fades in, then it can be held
    final box = t.getRect(card), selection = h.editor.doc.selection;
    final gesture = await t.startGesture(
      Offset(box.left + 20, box.bottom - 3),
      kind: PointerDeviceKind.mouse,
    );
    await t.pump();
    await gesture.moveBy(const Offset(60, 0));
    await t.pump();
    await gesture.moveBy(const Offset(60, 0));
    await gesture.up();
    await settle(t);
    expect(position(t).pixels, greaterThan(100));
    expect(h.editor.doc.selection, selection, reason: 'the thumb’s drag selects nothing');
  }, platform: TargetPlatform.macOS);

  editorTest('the caret moved into a column out of view brings it into view', wide, (t, h) async {
    final last = wide.indexOf('Unbreakablewordnumber7') + 4;
    await caretAt(t, h.editor, last);
    await settle(t);
    expect(position(t).pixels, greaterThan(0));
    final caret = h.editor.caretRect(last)!, box = t.getRect(card);
    expect(caret.left, greaterThanOrEqualTo(box.left));
    expect(caret.right, lessThanOrEqualTo(box.right));
    await caretAt(t, h.editor, wide.indexOf('Unbreakablewordnumber0'));
    await settle(t);
    expect(position(t).pixels, 0, reason: 'back to the first column');
  }, platform: TargetPlatform.macOS);

  editorTest('scrolled, its handles stay by the part in view', wide, (t, h) async {
    position(t).jumpTo(position(t).maxScrollExtent / 2);
    await settle(t);
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await t.sendEventToBinding(
      pointer.hover(t.getCenter(find.text('Unbreakablewordnumber4', findRichText: true))),
    );
    await settle(t);
    final box = t.getRect(card);
    final add = t.getCenter(find.byKey(const ValueKey('table-add-column')));
    expect(add.dx, closeTo(box.right, 40), reason: 'at the right edge in view, not the table’s far end');
    expect(t.getCenter(find.byKey(const ValueKey('table-row-grip'))).dx, closeTo(box.left, 40));
    final below = t.getCenter(find.byKey(const ValueKey('table-add-row')));
    expect(below.dx, inInclusiveRange(box.left, box.right));
    final grip = t.getCenter(find.byKey(const ValueKey('table-column-grip')));
    expect(grip.dx, inInclusiveRange(box.left, box.right));
  }, platform: TargetPlatform.macOS);

  final head = wide.split('\n').sublist(0, 5).join('\n');
  final words = '$head\n| short words | ${'some more words ' * 8} | 3 | 4 | 5 | 6 | 7 | 8 |\n\nEnd\n';
  editorTest('a table that scrolls gives its long cells a comfortable width before they wrap', words, (
    t,
    h,
  ) async {
    RenderParagraph text(String start) =>
        t.renderObject(find.textContaining(start, findRichText: true).first) as RenderParagraph;
    bool wraps(RenderParagraph p) => p.getMaxIntrinsicWidth(double.infinity) > p.size.width + 1;
    final long = text('some more words');
    expect(long.size.width, greaterThanOrEqualTo(180));
    expect(wraps(long), isTrue, reason: 'past that it wraps');
    expect(wraps(text('short words')), isFalse, reason: 'a short text stays on one line');
    position(t).jumpTo(position(t).maxScrollExtent);
    await settle(t);
    expect(t.takeException(), isNull);
  }, platform: TargetPlatform.iOS);
}

// Menus over the keyboard on the simulator (the keyboard used to hide some of a menu's rows; with
// `--dart-define=SHOTS=true`, a picture of each step: `SHOT:<name>`): the caret
// in a table's last row low in a note, the keyboard up (the simulator's own when it shows one,
// else its room set by the test), the row grip's menu and the cell's long menu ("Table…" in
// the edit menu) keep every item above the keyboard and the note's toolbar on it; the long one
// scrolls with its arrows. A mock note in memory, in the app.
import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:note_duo/editor/view/note_strip.dart';
import 'package:note_duo/editor/view/phone_toolbar.dart';

import '../../test/shell/support.dart';
import '../support.dart';

final budget = [
  '# Budget',
  '',
  for (var i = 1; i <= 4; i++) ...['Line $i of the plan.', ''],
  '| Item | Cost |',
  '| --- | ---: |',
  '| Rent | 900 |',
  '| Food | 300 |',
  '| Train | 60 |',
  '| Snacks | 25 |',
  '',
  'The end.',
  '',
].join('\n');

Future<void> _pump(WidgetTester t, [int times = 8]) async {
  for (var i = 0; i < times; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// The open menu's items: each one above [floor] (the toolbar's top on a phone, else the keyboard's), or scrolled off inside the
/// menu (then the menu's arrow says so).
void _itemsAbove(WidgetTester t, double floor, String what) {
  final items = find.descendant(of: find.byType(MenuEntry).last, matching: find.byType(FItem));
  expect(items.hitTestable(), findsWidgets, reason: what);
  for (final e in items.hitTestable().evaluate()) {
    final box = e.renderObject! as RenderBox;
    final r = box.localToGlobal(Offset.zero) & box.size;
    expect(r.bottom, lessThanOrEqualTo(floor + 0.5), reason: '$what: an item at $r');
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('menus keep above the keyboard and the toolbar on it', (t) async {
    await pumpNoteDuo(t, await hostWith({'Budget.md': budget}), alphaOpen());
    t.view
      ..resetPhysicalSize()
      ..resetDevicePixelRatio();
    tabsOf(t).open(note('Budget.md'));
    await t.pumpAndSettle();
    final e = t.state<NoteEditorState>(find.byType(NoteEditor));

    // The caret after "Snacks", the keyboard up.
    await shot(t, 'menu-keyboard-open');
    await t.tapAt(t.getRect(find.text('Snacks', findRichText: true)).centerRight - const Offset(2, 0));
    await _pump(t, 10);
    expect(e.hasFocus, isTrue);
    final ratio = t.view.devicePixelRatio;
    if (t.view.viewInsets.bottom == 0) {
      // ignore: avoid_print
      print('KEYBOARD: none shown by the simulator; its room set by the test');
      t.view.viewInsets = FakeViewPadding(bottom: 336 * ratio);
      await _pump(t, 6);
    } else {
      // ignore: avoid_print
      print('KEYBOARD: the simulator\'s, ${t.view.viewInsets.bottom / ratio} pt');
    }
    final keyboardTop = t.view.physicalSize.height / ratio - t.view.viewInsets.bottom / ratio;
    // A phone's toolbar floats over the keyboard; a wide window's strip is at the note's top.
    final phone = find.byType(NoteStrip).evaluate().isEmpty;
    final bar = t.getRect(find.byType(phone ? PhoneToolbar : NoteStrip));
    expect(bar.bottom, lessThanOrEqualTo(keyboardTop + 0.5), reason: 'the toolbar is clear of the keyboard');
    final floor = phone ? bar.top : keyboardTop;
    await shot(t, 'menu-keyboard-caret');

    // The row's grip, just over the toolbar: its menu above it, clear of the toolbar.
    final grip = find.byKey(const ValueKey('table-row-grip'));
    expect(grip.hitTestable(), findsOneWidget);
    await t.tap(grip);
    await pumpMenu(t);
    expect(find.byType(MenuEntry), findsOneWidget);
    _itemsAbove(t, floor, 'the row’s menu');
    await shot(t, 'menu-keyboard-row');
    await t.tapAt(const Offset(30, 140)); // closes it
    await pumpMenu(t);
    expect(find.byType(MenuEntry), findsNothing);
    expect(e.hasFocus, isTrue, reason: 'the keyboard stays');

    // The cell's menu ("Table…" in the edit menu), at the caret: long, it scrolls.
    final caret = e.caretRect(e.doc.selection.head)!;
    e.showBlockActions(caret);
    await pumpMenu(t);
    _itemsAbove(t, floor, 'the cell’s menu');
    if (phone) {
      final list = t.getRect(find.byKey(const Key('menu-more-below')).first);
      final caretLine = e.caretRect(e.doc.selection.head)!;
      expect(
        list.bottom,
        lessThanOrEqualTo(caretLine.top + 0.5),
        reason: 'above the caret’s line, not over it',
      );
    }
    await shot(t, 'menu-keyboard-cell');
    final more = find.byKey(const Key('menu-more-below'));
    for (var i = 0; i < 6 && more.hitTestable().evaluate().isNotEmpty; i++) {
      await t.tap(more);
      await pumpMenu(t);
      _itemsAbove(t, floor, 'the cell’s menu, scrolled');
    }
    await shot(t, 'menu-keyboard-cell-end');
    await t.tapAt(const Offset(30, 140));
    await pumpMenu(t);
    t.view.resetViewInsets();
  });
}

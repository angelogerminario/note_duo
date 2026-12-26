// Tables as text on the simulator (internal EDITOR §6; with
// `--dart-define=SHOTS=true`, a picture of each step: `SHOT:<name>`): a tap puts the note's
// caret in a cell, typing goes into its text with its look kept, the caret's cell shows its
// markers dimmed, ↓ and Return go through the rows, Shift-Return breaks a cell's line, a
// selection across cells tints them, a row's grip drags it and opens its menu, a column's grip
// drags it in one move. A mock note in memory, in the app.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/note_editor.dart';

import '../../test/editor/support.dart' show insert, keyboard, send, typeKeys;
import '../../test/shell/support.dart';
import '../support.dart';

const trip =
    '# Trip plan\n\nWhere we go, and what each day needs.\n\n'
    '| Day | City | Plan |\n'
    '| --- | :-: | --- |\n'
    '| Mon | Lisbon | **Tram 28** to the castle |\n'
    '| Tue | Sintra | Pena palace, then the `train` back |\n'
    '| Wed | Porto | [[Food list]] and a walk by the river |\n'
    '\nPacking comes next.\n';

Finder _cell(String text) => find.text(text, findRichText: true);

Future<void> _pump(WidgetTester t, [int times = 6]) async {
  for (var i = 0; i < times; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a table’s cells are the note’s text', (t) async {
    await pumpNoteDuo(t, await hostWith({'Trip.md': trip, 'Food list.md': '# Food\n'}), alphaOpen());
    t.view
      ..resetPhysicalSize()
      ..resetDevicePixelRatio();
    tabsOf(t).open(note('Trip.md'));
    await t.pumpAndSettle();
    final e = t.state<NoteEditorState>(find.byType(NoteEditor));
    String text() => e.doc.text;
    await shot(t, 'table-shown');

    // A tap in a cell: the note's caret there, after "Lisbon" (the centred column's right).
    await t.tapAt(t.getRect(_cell('Lisbon')).centerRight - const Offset(4, 0));
    await _pump(t);
    expect(e.hasFocus, isTrue);
    expect(e.doc.selection, TextSel.collapsed(trip.indexOf('Lisbon') + 6));
    expect(find.byType(Table), findsOneWidget);
    expect(
      // The table's (a phone's note has its name's field above it, internal 1182).
      find.descendant(of: find.byType(Table), matching: find.byType(EditableText)),
      findsNothing,
      reason: 'no field of its own',
    );
    await shot(t, 'table-caret');

    final style = t.widget<RichText>(_cell('Lisbon')).text.style;
    await typeKeys(t, e, ' & Cascais');
    await _pump(t, 2);
    expect(text(), trip.replaceFirst('Lisbon', 'Lisbon & Cascais'));
    expect(t.widget<RichText>(_cell('Lisbon & Cascais')).text.style, style, reason: 'its look kept');
    expect(keyboard(e).text, text());
    await shot(t, 'table-typed');

    // → into the next cell: its bold's markers shown, dimmed.
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _pump(t, 2);
    expect(_cell('**Tram 28** to the castle'), findsOneWidget);
    await shot(t, 'table-markers');

    // ← back, ↓ twice down the column, Return under the last row: a new one, typed into.
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await _pump(t, 2);
    final porto = text().indexOf('Porto');
    expect(e.doc.selection.head, inInclusiveRange(porto, porto + 5), reason: 'down the column');
    await send(t, e, insert(e, '\n'));
    await _pump(t, 2);
    expect(text().split('\n').where((l) => l.startsWith('|')), hasLength(6), reason: 'a row added');
    await typeKeys(t, e, 'Rest');
    expect(text(), contains(' Rest '));
    await _pump(t, 2);
    await shot(t, 'table-new-row');

    // Shift-Return: a line break in the cell.
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await typeKeys(t, e, 'Pack');
    await _pump(t, 2);
    expect(text(), contains('Rest<br>Pack'));
    await shot(t, 'table-line-break');

    // A selection across cells: tinted, the cells covered whole.
    e.select(TextSel(text().indexOf('Sintra'), text().indexOf('walk')));
    await _pump(t, 2);
    await shot(t, 'table-selection');

    // The caret's row's grip: dragged down a row, then its menu moves it back.
    e.select(TextSel.collapsed(text().indexOf('Mon') + 3));
    await _pump(t);
    final grip = find.byKey(const ValueKey('table-row-grip'));
    expect(grip.hitTestable(), findsOneWidget, reason: 'over the page’s margin');
    final step = t.getCenter(_cell('Tue')).dy - t.getCenter(_cell('Mon')).dy;
    await t.timedDrag(grip, Offset(0, step * 1.4), const Duration(milliseconds: 500));
    await _pump(t);
    expect(text(), contains('| Tue | Sintra |'));
    expect(text().indexOf('| Tue'), lessThan(text().indexOf('| Mon')));
    expect(e.doc.selection, TextSel.collapsed(text().indexOf('Mon') + 3), reason: 'the caret went with it');
    await shot(t, 'table-moved');
    await t.tap(grip);
    await pumpMenu(t);
    await shot(t, 'table-grip-menu');
    await t.tap(find.text('Move Row Up'));
    await pumpMenu(t);
    expect(text().indexOf('| Mon'), lessThan(text().indexOf('| Tue')));

    // The caret's column's grip: one sideways drag moves it (no tap first).
    e.select(TextSel.collapsed(text().indexOf('Sintra') + 2));
    await _pump(t);
    final columnGrip = find.byKey(const ValueKey('table-column-grip'));
    expect(columnGrip.hitTestable(), findsOneWidget);
    final across = t.getCenter(_cell('Plan')).dx - t.getCenter(_cell('City')).dx;
    final gesture = await t.startGesture(t.getCenter(columnGrip));
    for (var i = 1; i <= 10; i++) {
      await gesture.moveBy(Offset(across * 0.14, i.isEven ? 1 : -1));
      await t.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await _pump(t);
    expect(text(), contains('| Day | Plan | City |'), reason: 'the City column moved after Plan');
    await shot(t, 'table-column-moved');

    // Out of the table with ↓ from the last row's last line: the line under it.
    e.select(TextSel.collapsed(text().indexOf('Pack') + 4));
    await _pump(t, 2);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await _pump(t);
    expect(e.doc.blockAt(e.doc.selection.head).kind.name, isNot('table'));
    await shot(t, 'table-left');
  });
}

// ＋'s panel: named tiles in the keyboard's place. The swap moves nothing on the page, the text and
// the caret stay; a tile puts its thing in and brings the keyboard back; without a keyboard on
// screen the panel rises by itself and the keys go on typing. Mock notes only.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/insert_panel.dart';
import 'package:note_duo/editor/view/note_strip.dart';
import 'package:note_duo/editor/view/phone_toolbar.dart';

import '../layout_rules.dart';
import 'support.dart';

final note = 'Intro word\n\nNext\n${'\nMore\n' * 30}';
final panel = find.byType(InsertPanel);

Finder button(String label) => find.byKey(ValueKey('toolbar $label'));
Finder tab(String title) => find.byKey(ValueKey('toolbar $title'));

Future<void> window(WidgetTester t, Size size, {double keyboard = 0}) async {
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = size
    ..padding = const FakeViewPadding(bottom: 34)
    ..viewPadding = const FakeViewPadding(bottom: 34)
    ..viewInsets = FakeViewPadding(bottom: keyboard);
  addTearDown(t.view.reset);
  await t.pump();
}

/// The keyboard slides to [to] points, as the system moves it.
Future<void> keyboardTo(WidgetTester t, double to, {void Function()? each}) async {
  final from = t.view.viewInsets.bottom;
  for (var i = 1; i <= 6; i++) {
    t.view.viewInsets = FakeViewPadding(bottom: from + (to - from) * i / 6);
    await t.pump(const Duration(milliseconds: 40));
    each?.call();
  }
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> press(WidgetTester t, String label) async {
  await t.tap(button(label));
  await t.pump();
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
}

Future<void> pressTab(WidgetTester t, String title) async {
  await t.tap(tab(title));
  await t.pump();
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
}

/// The toolbar over it.
final _bar = find.byType(PhoneToolbar);

void main() {
  editorTest('＋ swaps the keyboard for the panel and back; nothing on the page moves', note, (t, h) async {
    await window(t, const Size(393, 852), keyboard: 336);
    final low = note.indexOf('More', 60);
    await caretAt(t, h.editor, low);
    await t.pump(const Duration(milliseconds: 500));
    final caret = h.editor.caretRect(low), bar = t.getRect(_bar).bottom;
    void still() {
      expect(h.editor.caretRect(low), caret, reason: 'the text stays');
      expect(t.getRect(_bar).bottom, closeTo(bar, 0.5), reason: 'the bar stays');
    }

    await t.tap(tab('Insert'));
    await t.pump();
    still();
    expect(h.editor.ime.attached, isFalse, reason: 'the keyboard was sent away');
    expect(h.editor.hasFocus, isTrue, reason: 'the note is still being edited');
    await keyboardTo(t, 0, each: still);
    expect(t.getRect(panel).top, closeTo(852 - 336, 0.5), reason: 'where the keyboard was');
    for (final label in ['Picture', 'Table', 'Link', 'Note Link', 'Tag', 'Callout', 'Code Block']) {
      expect(button(label).hitTestable(), findsOneWidget, reason: label);
      expectHittable(t, button(label));
    }
    expect(h.editor.doc.selection, TextSel.collapsed(low));

    await t.tap(tab('Back'));
    await t.pump();
    expect(h.editor.ime.attached, isTrue, reason: 'the keyboard is asked back');
    still();
    await keyboardTo(t, 336, each: still);
    expect(panel, findsNothing);
    expect(tab('Style').hitTestable(), findsOneWidget, reason: 'the main row again');
    await typeKeys(t, h.editor, 'x');
    expect(h.editor.doc.text, note.replaceRange(low, low, 'x'));
  }, platform: TargetPlatform.iOS);

  editorTest('a tile puts its thing in at the caret and brings the keyboard back', note, (t, h) async {
    await window(t, const Size(393, 852), keyboard: 336);
    await caretAt(t, h.editor, note.indexOf('Next') + 4);
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(tab('Insert'));
    await keyboardTo(t, 0);
    await t.tap(button('Tag'));
    await t.pump();
    expect(h.editor.doc.text, startsWith('Intro word\n\nNext #\n'));
    expect(h.editor.ime.attached, isTrue);
    expect(keyboard(h.editor).text, h.editor.doc.text, reason: 'the keyboard has the new text');
    await keyboardTo(t, 336);
    expect(panel, findsNothing);

    // Callout: a page of its own, ‹ back to the tiles.
    h.editor.select(TextSel.collapsed(h.editor.doc.text.indexOf('\n\n') + 1));
    await t.pump();
    await t.tap(tab('Insert'));
    await keyboardTo(t, 0);
    await press(t, 'Callout');
    await press(t, 'Back');
    expect(button('Table'), findsOneWidget);
    await press(t, 'Callout');
    await t.tap(button('Callout: Warning'));
    await t.pump();
    expect(h.editor.doc.text, contains('> [!warning]'));
    await keyboardTo(t, 336);
    expect(panel, findsNothing);
  }, platform: TargetPlatform.iOS);

  editorTest('Date opens a menu of days; the day picked closes the panel', note, (t, h) async {
    await window(t, const Size(393, 852), keyboard: 336);
    await caretAt(t, h.editor, note.indexOf('Next') + 4);
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(tab('Insert'));
    await keyboardTo(t, 0);
    await press(t, 'Date');
    expect(panel, findsOneWidget);
    await press(t, 'Today');
    expect(h.editor.doc.text, contains('Next${DateTime.now().year}-'));
    await keyboardTo(t, 336);
    expect(panel, findsNothing);
  }, platform: TargetPlatform.iOS);

  editorTest('a tap in the text closes it; ✕ ends the editing', note, (t, h) async {
    await window(t, const Size(393, 852), keyboard: 336);
    await caretAt(t, h.editor, 3);
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(tab('Insert'));
    await keyboardTo(t, 0);
    await t.tap(find.text('Next', findRichText: true));
    await t.pump(const Duration(milliseconds: 400));
    expect(h.editor.ime.attached, isTrue);
    await keyboardTo(t, 336);
    expect(panel, findsNothing);
    await t.tap(tab('Insert'));
    await keyboardTo(t, 0);
    await press(t, 'Hide keyboard');
    expect(h.editor.hasFocus, isFalse);
    expect(panel, findsNothing);
  }, platform: TargetPlatform.iOS);

  editorTest('with a hardware keyboard it rises by itself, typing goes on, Escape closes it', note, (
    t,
    h,
  ) async {
    await window(t, const Size(393, 852));
    await caretAt(t, h.editor, 5);
    await t.pump(const Duration(milliseconds: 500));
    final bar = t.getRect(_bar).bottom;
    await pressTab(t, 'Insert');
    expect(panel, findsOneWidget);
    expect(h.editor.ime.attached, isTrue, reason: 'the keys still type');
    expect(t.getRect(_bar).bottom, lessThan(bar), reason: 'the bar on top of it');
    expect(t.getRect(button('Table')).bottom, lessThan(852 - 34), reason: 'over the home indicator');
    await typeKeys(t, h.editor, 'x');
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(h.editor.doc.text, startsWith('Introx word'));
    expect(panel, findsNothing);
    await pressTab(t, 'Insert');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(panel, findsNothing);
    expect(h.editor.hasFocus, isTrue);
  }, platform: TargetPlatform.iOS);

  editorTest('closed from the callouts, it goes down whole: nothing is squeezed', note, (t, h) async {
    await window(t, const Size(393, 852));
    await caretAt(t, h.editor, 5);
    await t.pump(const Duration(milliseconds: 500));
    await pressTab(t, 'Insert');
    await press(t, 'Callout');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(t.takeException(), isNull);
    expect(panel, findsNothing);
  }, platform: TargetPlatform.iOS);

  editorTest('the keyboard doesn’t come back (a hardware one joined): the panel goes after a moment', note, (
    t,
    h,
  ) async {
    await window(t, const Size(393, 852), keyboard: 336);
    await caretAt(t, h.editor, 5);
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(tab('Insert'));
    await keyboardTo(t, 0);
    await press(t, 'Back');
    await t.pump(const Duration(milliseconds: 800));
    await t.pump(const Duration(milliseconds: 500));
    expect(panel, findsNothing);
  }, platform: TargetPlatform.iOS);

  editorTest('a small phone turned with it open: every tile in reach', note, (t, h) async {
    await window(t, const Size(669, 951), keyboard: 380);
    await caretAt(t, h.editor, 5);
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(tab('Insert'));
    await keyboardTo(t, 0);
    expect(button('Embed Note').hitTestable(), findsOneWidget);
    await window(t, const Size(669, 400));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(t.takeException(), isNull);
    expect(t.getRect(panel).height, lessThanOrEqualTo(201), reason: 'half the screen at most');
    await t.ensureVisible(button('Embed Note'));
    await t.pump();
    expect(button('Embed Note').hitTestable(), findsOneWidget);
    await window(t, const Size(461, 900));
    await t.pump(const Duration(milliseconds: 500));
    expect(button('Table').hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  }, platform: TargetPlatform.iOS);

  editorTest('the Duo unfolded with it open: it goes, the strip is at the top, the keyboard back', note, (
    t,
    h,
  ) async {
    await window(t, const Size(461, 900), keyboard: 336);
    await caretAt(t, h.editor, 5);
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(tab('Insert'));
    await keyboardTo(t, 0);
    expect(panel, findsOneWidget);
    await window(t, const Size(951, 669));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(panel, findsNothing);
    expect(h.editor.ime.attached, isTrue);
    expect(t.getRect(find.byType(NoteStrip)).top, 0);
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), isNull);
  }, platform: TargetPlatform.iOS);

  editorTest(
    'in a table’s cell the blocks are off, the words’ things on',
    '| A | B |\n| - | - |\n| 1 | 2 |\n',
    (t, h) async {
      await window(t, const Size(393, 852), keyboard: 336);
      await caretAt(t, h.editor, h.editor.doc.text.indexOf('1') + 1);
      await t.pump(const Duration(milliseconds: 500));
      await press(t, 'Back'); // from the table's page
      await t.tap(tab('Insert'));
      await keyboardTo(t, 0);
      final before = h.editor.doc.text;
      await t.tap(button('Divider'));
      await t.pump(const Duration(milliseconds: 300));
      expect(h.editor.doc.text, before);
      expect(panel, findsOneWidget);
      await t.tap(button('Tag'));
      await t.pump();
      expect(h.editor.doc.text, contains('| 1 # |'));
    },
    platform: TargetPlatform.iOS,
  );
}

// Two notes side by side from a link: ⌥-click opens it on the other side, the next one takes its
// place, a line shows the way for a moment; a phone's held link is a sheet, pulled up to open; on
// the unfolded Duo a tap opens beside. Mock files in memory.
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/workspace/workspace.dart';

import 'support.dart';

const _notes = {
  'Budget.md': 'For [[Kitchen]] and [[Lisbon]] and [[Nothing yet]] and [[#Part]].\n\n# Part\n\nWords.\n',
  'Kitchen.md': 'The counter arrives.\n',
  'Lisbon.md': 'Pack light.\n',
};

const _mac = Size(1200, 800), _phone = Size(393, 852), _duo = Size(951, 669);

final Finder _line = find.byKey(const Key('beside-line'));
final Finder _sheet = find.byKey(const Key('link-sheet'));

/// The middle of [word] as Budget's first line shows it.
Offset _word(WidgetTester tester, String word) {
  for (final p in tester.renderObjectList<RenderParagraph>(find.byType(RichText))) {
    final text = p.text.toPlainText();
    final at = text.indexOf(word);
    if (!text.contains('For ') || at < 0) continue;
    final boxes = p.getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + word.length));
    return p.localToGlobal(boxes.first.toRect().center);
  }
  throw StateError('no “$word” on the screen');
}

Future<void> _budget(WidgetTester tester, Size size) async {
  await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen(), size: size);
  tabsOf(tester).open(note('Budget.md'));
  await tester.pumpAndSettle();
}

Future<void> _altClick(WidgetTester tester, String word) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
  await tester.tapAt(_word(tester, word));
  await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
  await tester.pump();
}

String _shown(WidgetTester tester, int side) => workspaceOf(tester).panes[side].activeTab.destination.title;

void main() {
  testWidgets('⌥-click opens a link beside, the next takes its place, the line leaves', (tester) async {
    await _budget(tester, _mac);
    expect(_line, findsNothing);
    await _altClick(tester, 'Kitchen');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_line, findsOneWidget);
    expect((_shown(tester, 0), _shown(tester, 1)), ('Budget', 'Kitchen'));
    expect(workspaceOf(tester).focused, 0, reason: 'the note clicked in stays the one in use');
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(_line, findsNothing);

    await _altClick(tester, 'Lisbon');
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).panes, hasLength(2));
    expect((_shown(tester, 0), _shown(tester, 1)), ('Budget', 'Lisbon'));
    await closeApp(tester);
  });

  testWidgets('no line with Reduce Motion; a new tab where one side has room', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _budget(tester, _mac);
    await _altClick(tester, 'Kitchen');
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(_line, findsNothing);
    }
    expect(_shown(tester, 1), 'Kitchen');
    await closeApp(tester);

    await _budget(tester, const Size(720, 800));
    await _altClick(tester, 'Kitchen');
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).isSplit, isFalse);
    expect(tabTitles(tester), ['Budget', 'Kitchen']);
    await closeApp(tester);
  });

  testWidgets('a held link’s menu has Open Beside; ⌥↩ in the search opens beside', (tester) async {
    await _budget(tester, _mac);
    await tester.longPressAt(_word(tester, 'Kitchen'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('link-beside')));
    await tester.pumpAndSettle();
    expect((_shown(tester, 0), _shown(tester, 1)), ('Budget', 'Kitchen'));

    await press(tester, LogicalKeyboardKey.keyO, meta: true);
    await tester.enterText(
      find.descendant(of: find.byKey(const Key('command-dialog')), matching: find.byType(EditableText)),
      'lisbon',
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect((_shown(tester, 0), _shown(tester, 1)), ('Budget', 'Lisbon'));
    await closeApp(tester);
  });

  group('a phone’s held link', () {
    Future<void> hold(WidgetTester tester, String word) async {
      await tester.longPressAt(_word(tester, word));
      await tester.pumpAndSettle();
    }

    testWidgets('is a sheet with the note; pulled up it opens, a little goes back', (tester) async {
      await _budget(tester, _phone);
      await hold(tester, 'Kitchen');
      expect(find.descendant(of: _sheet, matching: find.text('Kitchen')), findsOneWidget);
      expect(
        find.descendant(of: _sheet, matching: find.textContaining('counter', findRichText: true)),
        findsOneWidget,
      );
      expect(pageTitle(tester), 'Budget');

      final rest = tester.getRect(_sheet).top;
      await tester.timedDragFrom(
        tester.getCenter(_sheet),
        const Offset(0, -40),
        const Duration(milliseconds: 400),
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(_sheet).top, moreOrLessEquals(rest, epsilon: 0.5));
      expect(pageTitle(tester), 'Budget');

      // By its grabber.
      await tester.timedDragFrom(
        Offset(_phone.width / 2, rest - 4),
        const Offset(0, -200),
        const Duration(milliseconds: 400),
      );
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
      expect(pageTitle(tester), 'Kitchen');
      await closeApp(tester);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('pulled down goes; its buttons open the note and edit the link', (tester) async {
      await _budget(tester, _phone);
      await hold(tester, 'Kitchen');
      await tester.dragFrom(tester.getCenter(_sheet), const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
      expect(pageTitle(tester), 'Budget');

      await hold(tester, 'Kitchen');
      await tester.tap(find.byKey(const Key('link-sheet-open')));
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
      expect(pageTitle(tester), 'Kitchen');

      tabsOf(tester).goBack();
      await tester.pumpAndSettle();
      await hold(tester, 'Lisbon');
      await tester.tap(find.byKey(const Key('link-sheet-edit')));
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
      expect(find.textContaining('[[Lisbon', findRichText: true), findsWidgets, reason: 'its source shows');
      await closeApp(tester);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('to a note not there yet keeps the menu', (tester) async {
      await _budget(tester, _phone);
      await hold(tester, 'Nothing yet');
      expect(_sheet, findsNothing);
      expect(find.byKey(const Key('link-open')), findsOneWidget);
      await closeApp(tester);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });

  testWidgets('on the unfolded Duo a tap opens beside, a heading here stays here', (tester) async {
    addTearDown(tester.view.display.reset);
    tester.view.display.size = _duo * 2;
    await _budget(tester, _duo);
    await tester.tapAt(_word(tester, 'Part'));
    await tester.pumpAndSettle();
    expect(workspaceOf(tester).isSplit, isFalse);
    tabsOf(tester).open(note('Budget.md'));
    await tester.pumpAndSettle();
    await tester.tapAt(_word(tester, 'Kitchen'));
    await tester.pumpAndSettle();
    if (!unfoldedDuoTapsBeside) {
      expect(workspaceOf(tester).isSplit, isFalse);
      expect(pageTitle(tester), 'Kitchen');
      return closeApp(tester);
    }
    expect(_shown(tester, 1), 'Kitchen');
    await tester.tapAt(_word(tester, 'Lisbon'));
    await tester.pumpAndSettle();
    expect((_shown(tester, 0), _shown(tester, 1)), ('Budget', 'Lisbon'));
    await closeApp(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}

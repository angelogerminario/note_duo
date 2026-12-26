// The note beside the search's results: the active row's, read once it stays, never a late one; no
// second side without the room; every result says its folder. Mock files in memory.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/editor.dart';
import 'package:vault/vault.dart';

import '../../shell/support.dart';

const _notes = {
  'Budget.md': '# Budget\n\nKitchen money.',
  'Projects/Budget 2027.md': '# Budget 2027\n\nThe oven waits.',
  'Projects/Budget old.md': 'Long gone.',
  'Projects/Lisbon.md': '# Lisbon\n\nSee the budget there.',
};

final Finder _beside = find.byKey(const Key('command-beside'));

Finder _looked(String words) =>
    find.descendant(of: _beside, matching: find.textContaining(words, findRichText: true));

Future<void> _search(WidgetTester tester, String text) async {
  await press(tester, LogicalKeyboardKey.keyO, meta: true);
  await tester.enterText(
    find.descendant(of: find.byKey(const Key('command-dialog')), matching: find.byType(EditableText)),
    text,
  );
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the active row’s note shows beside the rows once it stays; ↵ opens it', (tester) async {
    await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen(), size: const Size(1100, 800));
    await _search(tester, 'budget');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(_looked('Kitchen money'), findsOneWidget);

    // Down fast: nothing is read on the way.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(_looked('Kitchen money'), findsOneWidget, reason: 'the last one stays meanwhile');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(_looked('Long gone'), findsOneWidget);
    expect(_looked('Kitchen money'), findsNothing);
    await press(tester, LogicalKeyboardKey.enter);
    expect(pageTitle(tester), 'Budget old', reason: 'the one that was shown');
    await closeApp(tester);
  });

  testWidgets('every result says its folder, on a phone too, where nothing is beside', (tester) async {
    for (final size in const [Size(1100, 800), Size(393, 852)]) {
      await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen(), size: size);
      await _search(tester, 'budget');
      expect(_beside, size.width > 600 ? findsOneWidget : findsNothing);
      for (final (key, folder) in [
        ('quick-switcher:Budget.md', 'Alpha'),
        ('quick-switcher:Projects/Budget 2027.md', 'Projects'),
        ('quick-switcher-hit:Projects/Lisbon.md', 'Projects'),
      ]) {
        final row = find.byKey(ValueKey(key));
        expect(
          find.descendant(of: row, matching: find.text(folder)),
          findsOneWidget,
          reason: '$key $size',
        );
      }
      await closeApp(tester);
    }
  });

  testWidgets('an answer that comes late is dropped', (tester) async {
    final host = await hostWith(_notes);
    await pumpNoteDuo(tester, host, alphaOpen(), size: const Size(1100, 800));
    await _search(tester, 'budget');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    final gate = host.readGate = Completer<void>();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200)); // the second row's read waits
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    host.readGate = null;
    gate.complete();
    await tester.pumpAndSettle();
    expect(_looked('Kitchen money'), findsOneWidget);
    await closeApp(tester);
  });

  test('a note’s top ends at a line, never inside a letter', () {
    Uint8List bytes(String s) => encodeText(s);
    expect(decodeText(topOf(bytes('one\ntwö\nthree\n'), 7)), 'one\n');
    expect(decodeText(topOf(bytes('short'), 8)), 'short');
  });
}

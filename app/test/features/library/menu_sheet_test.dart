// A held file's or folder's menu: on a phone a sheet from the bottom with everything the menu has;
// on an iPad and a Mac the menu at the pointer. Mock files in memory.
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/vault.dart';

import '../../layout_rules.dart';
import '../../shell/support.dart';

Finder _key(String key) => find.byKey(ValueKey(key));
Finder _row(String path) => _key('sidebar-file-$path');

const _phone = Size(393, 852);
const _notes = {
  'Ideas.md': '# Ideas',
  'Travel/Packing.md': 'socks',
  'Travel/Hotel.md': 'x',
  'Work/Plan.md': 'y',
};

Future<void> _open(WidgetTester tester, Size size) async {
  await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen(), sidebarFirst: true, size: size);
  await tester.pumpAndSettle();
}

Future<void> _hold(WidgetTester tester, String path) async {
  await tester.ensureVisible(_row(path));
  await tester.pumpAndSettle();
  await tester.longPress(_row(path));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(_key(key));
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
}

/// The keyed items the menu open now has.
void _expectItems(WidgetTester tester, List<String> keys) {
  for (final key in keys) {
    expect(_key(key).hitTestable(), findsOneWidget, reason: key);
    expectOnScreen(tester, _key(key));
    expectHittable(tester, _key(key));
  }
}

void main() {
  testWidgets('a phone: a folder’s menu is a sheet at the bottom that says whose it is', (tester) async {
    await _open(tester, _phone);
    await _hold(tester, 'Travel');
    final sheet = _key('app-sheet');
    expect(sheet, findsOneWidget);
    expect(tester.getRect(sheet).bottom, moreOrLessEquals(_phone.height, epsilon: 1));
    expect(find.descendant(of: sheet, matching: find.text('Travel')), findsOneWidget);
    expect(find.text('Folder · 2 notes'), findsOneWidget);
    _expectItems(tester, [
      'menu-new',
      'menu-pin',
      'menu-rename',
      'menu-move',
      'menu-folder-look',
      'menu-copy-path',
      'menu-trash',
    ]);

    await _tap(tester, 'menu-new');
    for (final kind in ['Note', 'Canvas', 'Paper', 'Flashcards', 'Kanban', 'Folder']) {
      expect(find.text(kind).hitTestable(), findsOneWidget);
    }
    await _tap(tester, 'menu-back');
    expect(_key('menu-pin').hitTestable(), findsOneWidget);
    await _tap(tester, 'menu-new');
    await tester.tap(find.text('Note').hitTestable());
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(await sessionOf(tester).vault.exists(VaultPath('Travel/Untitled.md')), isTrue);
    await closeApp(tester);
  });

  testWidgets('a phone: a file’s sheet has all its menu has, and does it', (tester) async {
    await _open(tester, _phone);
    await _hold(tester, 'Ideas.md');
    _expectItems(tester, [
      'menu-open',
      'menu-pin',
      'menu-rename',
      'menu-move',
      'menu-duplicate',
      'menu-copy-path',
      'menu-trash',
    ]);
    await _tap(tester, 'menu-rename');
    expect(_key('app-sheet'), findsNothing);
    await tester.enterText(_key('rename-field'), 'Thoughts');
    await _tap(tester, 'rename-confirm');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(_row('Thoughts.md'), findsOneWidget);

    await _hold(tester, 'Thoughts.md');
    await tester.tapAt(const Offset(200, 60)); // outside: only closes it
    await tester.pumpAndSettle();
    expect(_key('app-sheet'), findsNothing);
    expect(workspaceOf(tester).activeTab.destination.path, isNull);
    await closeApp(tester);
  });

  testWidgets('a phone: a hold that moves still drags', (tester) async {
    await _open(tester, _phone);
    await tester.ensureVisible(_row('Ideas.md'));
    await tester.pumpAndSettle();
    final drag = await tester.startGesture(tester.getCenter(_row('Ideas.md')));
    await tester.pump(const Duration(milliseconds: 600));
    await drag.moveTo(tester.getCenter(_row('Travel')) + const Offset(0, 4));
    await tester.pump();
    await drag.moveBy(const Offset(4, 0));
    await tester.pump();
    await drag.up();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(_key('app-sheet'), findsNothing);
    expect(await sessionOf(tester).vault.exists(VaultPath('Travel/Ideas.md')), isTrue);
    await closeApp(tester);
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
    testWidgets('${platform.name}, a wide window: the menu, at the pointer', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        await _open(tester, const Size(1100, 800));
        final at = tester.getCenter(_row('Travel'));
        if (platform == TargetPlatform.iOS) {
          await tester.longPressAt(at);
        } else {
          await tester.tapAt(at, buttons: 2);
        }
        await tester.pumpAndSettle();
        expect(_key('app-sheet'), findsNothing);
        expect(_key('menu-new'), findsOneWidget);
        expect(_key('menu-trash'), findsOneWidget);
        await closeApp(tester);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}

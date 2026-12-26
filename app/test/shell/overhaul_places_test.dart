// Small rules of the shell: lists run under the bar of screens with room at their end, Home's six tiles all
// fit, every page's name starts at one place, the open tab keeps its whole name among many. Mock files in
// memory.
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../layout_rules.dart';
import 'support.dart';

Finder _key(String key) => find.byKey(Key(key));

const _mac = Size(1200, 800), _phone = Size(393, 852);

final _many = {for (var i = 0; i < 60; i++) 'Note $i.md': 'Words'};

void main() {
  for (final (device, size, list) in [('a Mac', _mac, 'sidebar-list'), ('a phone', _phone, 'home-page')]) {
    testWidgets('$device: the files run under the bar of screens, the last one clear of it', (tester) async {
      await pumpNoteDuo(tester, await hostWith(_many), alphaOpen(), size: size);
      final bar = tester.getRect(_key('screen-bar'));
      expect(tester.getRect(_key(list)).bottom, greaterThan(bar.bottom), reason: 'no band cut above the bar');
      final position = tester
          .state<ScrollableState>(find.descendant(of: _key(list), matching: find.byType(Scrollable)).first)
          .position;
      // Its rows are built as they come: the end moves until it is reached.
      for (var i = 0; i < 20 && position.pixels < position.maxScrollExtent; i++) {
        position.jumpTo(position.maxScrollExtent);
        await tester.pumpAndSettle();
      }
      final last = [
        for (final row in find.byType(FSidebarItem).evaluate())
          tester.getRect(find.byElementPredicate((e) => e == row)).bottom,
      ].reduce((a, b) => a > b ? a : b);
      expect(last, lessThanOrEqualTo(bar.top));
      await closeApp(tester);
    });
  }

  testWidgets('Home’s six tiles all fit beside the sidebar', (tester) async {
    await pumpNoteDuo(tester, await hostWith({'A.md': 'x'}), alphaOpen(), size: const Size(1000, 800));
    for (final kind in ['note', 'canvas', 'paper', 'flashcards', 'board', 'folder']) {
      expectOnScreen(tester, _key('home-new-$kind'), reason: kind);
    }
    await closeApp(tester);
  });

  for (final (device, size) in [('a Mac', _mac), ('a phone', _phone)]) {
    testWidgets('$device: a board’s and a tag’s name start as high as a note’s', (tester) async {
      final host = await hostWith({
        'Plan.md': 'Words #garden',
        'Board.md': '---\nkanban-plugin: board\n---\n\n## To do\n\n- [ ] One\n',
      });
      await pumpNoteDuo(tester, host, alphaOpen(), size: size);
      Future<Offset> place(Destination page, String name) async {
        tabsOf(tester).open(page);
        await tester.pumpAndSettle();
        final style = pageNameStyle(
          tester.element(
            _key('screen-bar').evaluate().isEmpty ? find.byType(Navigator).last : _key('screen-bar'),
          ),
        );
        final named = find
            .byWidgetPredicate((w) => w is Text && w.data == name && w.style?.fontSize == style.fontSize)
            .hitTestable();
        return tester.getTopLeft(named.first);
      }

      final board = await place(Destination.open(VaultPath('Board.md'), VaultItemKind.note), 'Board');
      final tag = await place(const TagDestination('garden'), '#garden');
      expect(tag.dy, moreOrLessEquals(board.dy, epsilon: 1));
      await closeApp(tester);
    });
  }

  testWidgets('many tabs: the open one keeps its whole name and its ×, the others are even', (tester) async {
    const long = 'Projekt';
    await pumpNoteDuo(tester, await hostWith({'$long.md': 'x', ..._many}), alphaOpen(), size: _mac);
    final tabs = tabsOf(tester)..open(NoteDestination(VaultPath('$long.md')));
    for (var i = 0; i < 9; i++) {
      tabs.openInNewTab(NoteDestination(VaultPath('Note $i.md')));
    }
    await tester.pumpAndSettle();
    final ids = [for (final t in workspaceOf(tester).tabs) t.id];
    double width(int id) => tester.getSize(find.byKey(ValueKey(id))).width;
    tabs.activate(ids.first);
    await tester.pumpAndSettle();
    final title = tester.renderObject<RenderParagraph>(
      find.descendant(of: find.byKey(ValueKey('tab-title-${ids.first}')), matching: find.byType(RichText)),
    );
    expect(title.didExceedMaxLines, isFalse);
    expect(find.byKey(ValueKey('tab-close-${ids.first}')).hitTestable(), findsOneWidget);
    expect(width(ids[1]), width(ids[2]));
    expect(width(ids[1]), lessThan(width(ids.first)));

    // A drag along the strip lands where it is let go, wide tab or not.
    final drag = await tester.startGesture(
      tester.getCenter(find.byKey(ValueKey('tab-title-${ids.first}'))),
      kind: PointerDeviceKind.mouse,
    );
    for (var i = 0; i < 10; i++) {
      await drag.moveBy(Offset(width(ids[1]) * 0.2, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await drag.up();
    await tester.pumpAndSettle();
    final after = [for (final t in workspaceOf(tester).tabs) t.id];
    expect(after.toSet(), ids.toSet());
    expect(after.first, isNot(ids.first), reason: 'moved');
    expect(tester.takeException(), isNull);
    await closeApp(tester);
  });
}

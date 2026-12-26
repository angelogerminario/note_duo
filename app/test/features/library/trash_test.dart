// Deleting (the trash's notice, its Undo, the question for a folder with notes) and the Trash's
// page with Put Back. Mock files in memory.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../../shell/support.dart';

Finder _key(String key) => find.byKey(ValueKey(key));
Finder _row(String path) => _key('sidebar-file-$path');

Future<void> _settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await _settle(tester);
}

/// Move to Trash, from [path]'s row's menu.
Future<void> _delete(WidgetTester tester, String path) async {
  await tester.longPress(_row(path));
  await tester.pumpAndSettle();
  await _tap(tester, _key('menu-trash'));
}

Future<String> _read(WidgetTester tester, String path) => sessionOf(tester).vault.readText(VaultPath(path));
Future<bool> _exists(WidgetTester tester, String path) => sessionOf(tester).vault.exists(VaultPath(path));

/// Any notice gone by itself, then the app.
Future<void> _close(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 10));
  await closeApp(tester);
}

void main() {
  final notes = {
    'Ideas.md': '# Ideas',
    'Travel/Packing.md': 'socks',
    'Travel/Rome/Hotel.md': 'x',
    'Travel/map.png': '',
    'Scans/a.png': '',
  };

  for (final (device, size) in [('a phone', const Size(393, 852)), ('a wide window', treeWindow)]) {
    testWidgets('$device: a file goes at once, Undo brings it and its pin back', (tester) async {
      await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: size);
      await _tap(tester, _row('Travel'));
      await tester.longPress(_row('Travel/Packing.md'));
      await tester.pumpAndSettle();
      await _tap(tester, _key('menu-pin'));
      await _delete(tester, 'Travel/Packing.md');
      expect(_key('trash-dialog'), findsNothing);
      expect(await _exists(tester, 'Travel/Packing.md'), isFalse);
      expect(_key('sidebar-pin-Travel/Packing.md'), findsNothing);
      expect(find.text('“Packing” is in the trash'), findsOneWidget);
      final undo = _key('notice-undo');
      expect(undo.hitTestable(), findsOneWidget);
      if (_key('screen-bar').hitTestable().evaluate().isNotEmpty) {
        expect(tester.getRect(_key('trash-notice')).overlaps(tester.getRect(_key('screen-bar'))), isFalse);
      }
      await tester.tap(undo);
      await _settle(tester);
      expect(await _read(tester, 'Travel/Packing.md'), 'socks');
      expect(_key('sidebar-pin-Travel/Packing.md'), findsOneWidget);
      expect(find.text('“Packing” is in the trash'), findsNothing);
      await _close(tester);
    });
  }

  testWidgets('the notice goes by itself; the file stays in the trash', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: treeWindow);
    await _delete(tester, 'Ideas.md');
    expect(_key('notice-undo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(_key('notice-undo'), findsNothing);
    expect(await sessionOf(tester).vault.fs.stat('.trash/Ideas.md'), isNotNull);
    await _close(tester);
  });

  testWidgets('a note open with something just typed: Undo brings the words back too', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: treeWindow);
    await _tap(tester, _row('Ideas.md'));
    final session = sessionOf(tester);
    var saved = false;
    final gone = session.addDocument(
      _Typed(() async {
        saved = true;
        await session.vault.writeText(VaultPath('Ideas.md'), '# Ideas\n\nnew');
      }),
    );
    await _delete(tester, 'Ideas.md');
    gone();
    expect(saved, isTrue);
    await _tap(tester, _key('notice-undo'));
    expect(await _read(tester, 'Ideas.md'), '# Ideas\n\nnew');
    await _close(tester);
  });

  testWidgets('a folder with notes asks and says how many; an empty one goes', (tester) async {
    final host = await hostWith(notes);
    await host.files['a']!.createFolder('Empty');
    await pumpNoteDuo(tester, host, alphaOpen(), sidebarFirst: true, size: treeWindow);
    await _delete(tester, 'Travel');
    expect(_key('trash-dialog'), findsOneWidget);
    expect(find.textContaining('2 notes'), findsOneWidget);
    await _tap(tester, find.text('Cancel'));
    expect(await _exists(tester, 'Travel/Packing.md'), isTrue);

    await _delete(tester, 'Scans');
    expect(find.textContaining('1 file'), findsOneWidget);
    await _tap(tester, find.text('Cancel'));

    await _delete(tester, 'Travel');
    await _tap(tester, _key('trash-confirm'));
    expect(await _exists(tester, 'Travel'), isFalse);
    await _tap(tester, _key('notice-undo'));
    expect(await _read(tester, 'Travel/Rome/Hotel.md'), 'x');

    await _delete(tester, 'Empty');
    expect(_key('trash-dialog'), findsNothing);
    expect(await _exists(tester, 'Empty'), isFalse);
    await _close(tester);
  });

  for (final (device, size) in [('a phone', const Size(393, 852)), ('a wide window', treeWindow)]) {
    testWidgets('$device: the Trash lists what was deleted, each with Put Back', (tester) async {
      final host = await hostWith({...notes, '.trash/Theirs.md': 'from Obsidian'});
      await pumpNoteDuo(tester, host, alphaOpen(), sidebarFirst: true, size: size);
      await _tap(tester, _row('Travel'));
      await _delete(tester, 'Travel/Packing.md');
      await tester.pump(const Duration(seconds: 10));
      await _tap(tester, sidebarRow('sidebar-trash'));
      expect(workspaceOf(tester).activeTab.destination, const TrashDestination());
      expect(find.text('Packing'), findsOneWidget);
      expect(find.textContaining('From Travel'), findsOneWidget);
      expect(find.text('Theirs'), findsOneWidget);
      expect(find.textContaining('Folder not known'), findsOneWidget);

      await _tap(tester, _key('put-back-Packing.md'));
      expect(await _read(tester, 'Travel/Packing.md'), 'socks');
      expect(_key('put-back-Packing.md'), findsNothing);
      expect(find.text('“Packing” was restored to Travel'), findsOneWidget);

      await _tap(tester, _key('put-back-Theirs.md'));
      expect(await _read(tester, 'Theirs.md'), 'from Obsidian');
      expect(find.textContaining('was restored to the vault root'), findsOneWidget);
      expect(_key('trash-empty'), findsOneWidget);
      await _close(tester);
    });
  }

  for (final (device, size, more) in [
    ('a phone', const Size(393, 852), 'phone-more'),
    ('a wide window', treeWindow, 'trash-more'),
  ]) {
    testWidgets('$device: ⋯ empties the Trash, once said yes to', (tester) async {
      final host = await hostWith({...notes, '.trash/Old.md': 'x', '.trash/Dir/a.md': 'y'});
      await pumpNoteDuo(tester, host, alphaOpen(), size: size);
      tabsOf(tester).open(const TrashDestination());
      await _settle(tester);
      Future<void> ask() async {
        await _tap(tester, _key(more));
        await _tap(tester, _key('empty-trash'));
        expect(find.textContaining('deletes 2 items'), findsOneWidget);
      }

      await ask();
      await _tap(tester, find.text('Cancel'));
      expect(_key('trash-Old.md'), findsOneWidget);
      expect(await _exists(tester, '.trash/Old.md'), isTrue);

      await ask();
      await _tap(tester, _key('empty-trash-confirm'));
      expect(_key('trash-empty'), findsOneWidget);
      expect(await _exists(tester, '.trash/Old.md'), isFalse);
      expect(await _exists(tester, '.trash/Dir'), isFalse);
      expect(await _read(tester, 'Ideas.md'), '# Ideas');
      await _close(tester);
    });
  }

  testWidgets('a name taken again: put back under a free one, and it says so', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: treeWindow);
    await _delete(tester, 'Ideas.md');
    await sessionOf(tester).vault.writeText(VaultPath('Ideas.md'), 'another');
    await _tap(tester, _key('notice-undo'));
    expect(await _read(tester, 'Ideas.md'), 'another');
    expect(await _read(tester, 'Ideas 1.md'), '# Ideas');
    expect(find.textContaining('with a new name'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('a read-only vault has no Trash row', (tester) async {
    const picked = VaultRecord(id: 'a', kind: VaultKind.folder, name: 'Picked', bookmark: 'bm');
    await pumpNoteDuo(
      tester,
      await hostWith({...notes, '.trash/Old.md': 'x'}),
      MemoryVaultRegistryStore(const VaultList([picked], 'a')),
      sidebarFirst: true,
      size: treeWindow,
    );
    expect(_row('Ideas.md'), findsOneWidget);
    expect(_key('sidebar-trash'), findsNothing);
    // Its page, from tabs kept from when it could be written: a list only.
    tabsOf(tester).open(const TrashDestination());
    await _settle(tester);
    expect(_key('trash-Old.md'), findsOneWidget);
    expect(find.text('Put Back'), findsNothing);
    await _close(tester);
  });
}

final class _Typed implements OpenDocument {
  _Typed(this._save);

  final Future<void> Function() _save;

  @override
  Future<void> flush() => _save();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

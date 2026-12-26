import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';
import 'package:sync/sync.dart';

import '../bootstrap/support.dart';
import 'fake_sync.dart';

// A conflict's two versions, in a panel over the sync panel: which one is written.

const plans = ConflictItem(copyPath: 'Plans (iPad).md', notePath: 'Plans.md', device: 'iPad', date: '');
const board = ConflictItem(
  copyPath: 'Board (iPad).canvas',
  notePath: 'Board.canvas',
  device: 'iPad',
  date: '',
);
const photo = ConflictItem(copyPath: 'Photo (iPad).png', notePath: 'Photo.png', device: 'iPad', date: '');

Future<FakeSync> openConflict(
  WidgetTester tester,
  ConflictItem conflict,
  Map<String, String> texts, {
  Size size = const Size(590, 900),
}) async {
  final sync = FakeSync(state(conflicts: [conflict]))..texts.addAll(texts);
  await pumpNoteDuo(
    tester,
    FakeVaultHost(),
    MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
    sync: sync,
    size: size,
  );
  for (final k in ['git-attention', 'sync-conflict-${conflict.notePath}']) {
    await tester.ensureVisible(key(k));
    await tester.tap(key(k));
    await tester.pumpAndSettle();
  }
  return sync;
}

Future<void> press(WidgetTester tester, String k) async {
  await tester.ensureVisible(key(k));
  await tester.tap(key(k));
  await tester.pumpAndSettle();
}

Future<void> save(WidgetTester tester) async {
  await tester.ensureVisible(key('conflict-save'));
  await tester.tap(key('conflict-save'));
  await tester.pumpAndSettle();
}

const both = {'Plans.md': 'a\nm1\nb\nm2\nc\n', 'Plans (iPad).md': 'a\nt1\nb\nt2\nc\n'};

void main() {
  for (final (name, size) in [('a phone', const Size(393, 800)), ('a wide window', const Size(1300, 900))]) {
    group(name, () {
      testWidgets('mine unless another is picked', (tester) async {
        final sync = await openConflict(tester, plans, both, size: size);
        expect(find.textContaining('Changed in 2 places'), findsOneWidget);
        await save(tester);
        expect(sync.calls.last, 'resolve Plans.md');
        expect(sync.resolved.single, both['Plans.md']);
        expect(key('sync-panel'), findsOneWidget, reason: 'back to the panel');
        await closeApp(tester);
      });

      testWidgets('a tap on theirs keeps theirs there, and mine elsewhere', (tester) async {
        final sync = await openConflict(tester, plans, both, size: size);
        await press(tester, 'conflict-keep-theirs-1');
        await save(tester);
        expect(sync.resolved.single, 'a\nt1\nb\nm2\nc\n');
        await closeApp(tester);
      });

      testWidgets('back to mine after theirs; both ticked; the last tick stays', (tester) async {
        final sync = await openConflict(tester, plans, both, size: size);
        await press(tester, 'conflict-keep-theirs-1');
        await press(tester, 'conflict-keep-mine-1');
        await press(tester, 'conflict-tick-mine-1');
        await press(tester, 'conflict-tick-theirs-3');
        await save(tester);
        expect(sync.resolved.single, 'a\nm1\nb\nm2\nt2\nc\n');
        await closeApp(tester);
      });

      testWidgets('keep all of one, byte for byte', (tester) async {
        const texts = {'Plans.md': 'x\r\nmine\r\ny', 'Plans (iPad).md': 'x\r\ntheirs\r\ny\r\n'};
        final sync = await openConflict(tester, plans, texts, size: size);
        await press(tester, 'conflict-all-theirs');
        await save(tester);
        await press(tester, 'sync-conflict-Plans.md');
        await press(tester, 'conflict-all-theirs');
        await press(tester, 'conflict-all-mine');
        await save(tester);
        expect(sync.resolved, [texts['Plans (iPad).md'], texts['Plans.md']]);
        await closeApp(tester);
      });
    });
  }

  testWidgets('side by side where there is room, one over the other on a phone', (tester) async {
    await openConflict(tester, plans, both, size: const Size(1300, 900));
    final mine = tester.getRect(key('conflict-keep-mine-1')),
        theirs = tester.getRect(key('conflict-keep-theirs-1'));
    expect(theirs.left, greaterThanOrEqualTo(mine.right));
    expect(theirs.top, mine.top);
    await closeApp(tester);
    await openConflict(tester, plans, both, size: const Size(393, 800));
    expect(
      tester.getRect(key('conflict-keep-theirs-1')).top,
      greaterThanOrEqualTo(tester.getRect(key('conflict-keep-mine-1')).bottom),
    );
    await closeApp(tester);
  });

  testWidgets('Later leaves it as it is', (tester) async {
    final sync = await openConflict(tester, plans, both);
    await press(tester, 'conflict-keep-theirs-1');
    await press(tester, 'conflict-later');
    expect(key('conflict-resolver'), findsNothing);
    expect(sync.calls, isEmpty);
    await closeApp(tester);
  });

  testWidgets('a version that changed since it was shown isn’t written over', (tester) async {
    final sync = await openConflict(tester, plans, both);
    await press(tester, 'conflict-keep-theirs-1');
    sync.texts['Plans.md'] = 'a\nm1 and more\nb\nt2\nc\n';
    await save(tester);
    expect(sync.resolved, isEmpty);
    expect(find.textContaining('The note has changed'), findsOneWidget);
    expect(find.textContaining('Changed in one place'), findsOneWidget);
    await save(tester);
    expect(sync.resolved.single, 'a\nm1 and more\nb\nt2\nc\n');
    await closeApp(tester);
  });

  testWidgets('only line breaks differ: it says so, and writes the one picked', (tester) async {
    final sync = await openConflict(tester, plans, {'Plans.md': 'a\nb', 'Plans (iPad).md': 'a\nb\n'});
    expect(find.textContaining('Only the line breaks differ'), findsOneWidget);
    await press(tester, 'conflict-keep-theirs-1');
    await save(tester);
    expect(sync.resolved.single, 'a\nb\n');
    await closeApp(tester);
  });

  testWidgets('a canvas is kept whole: parts of two would not be one', (tester) async {
    final sync = await openConflict(tester, board, {
      'Board.canvas': '{}',
      'Board (iPad).canvas': '{"nodes":[]}',
    });
    await press(tester, 'conflict-use-theirs');
    expect(sync.calls, ['take Board (iPad).canvas']);
    await closeApp(tester);
  });

  testWidgets('a file that isn’t text: keep mine, or use theirs', (tester) async {
    final sync = await openConflict(tester, photo, const {});
    expect(find.textContaining('“Photo” is yours'), findsOneWidget);
    await tester.tap(key('conflict-use-theirs'));
    await tester.pumpAndSettle();
    await tester.tap(key('sync-conflict-Photo.png'));
    await tester.pumpAndSettle();
    await tester.tap(key('conflict-keep-mine'));
    await tester.pumpAndSettle();
    expect(sync.calls, ['take Photo (iPad).png', 'resolve Photo.png']);
    expect(sync.resolved, [null]);
    await closeApp(tester);
  });
}

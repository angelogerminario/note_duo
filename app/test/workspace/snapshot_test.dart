// Destinations, moves and the saved workspace, JSON this version can't read, and the file
// store.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:obsidian_md/obsidian_md.dart';
import 'package:vault/vault.dart';

List<Destination> currents(Workspace ws) => [for (final t in ws.tabs) t.destination];

void main() {
  test('folder destinations', () {
    final move = PathMove(VaultPath('A'), VaultPath('B/C'));
    expect(move.destination(VaultPath('A/x.md')), VaultPath('B/C/x.md'));
    expect(move.destination(VaultPath('A')), VaultPath('B/C'));
    expect(move.destination(VaultPath('AB/x.md')), isNull);
  });

  test('snapshot round trip', () {
    var ws = Workspace()
        .open(Destination.home)
        .open(NoteDestination(VaultPath('a.md')))
        .open(NoteDestination(VaultPath('b.md'), anchor: 'L3'))
        .openInNewTab(CanvasDestination(VaultPath('c.canvas')))
        .open(Destination.home)
        .goBack();
    ws = ws.setView(
      ws.tabs[0].current.id,
      const EditorViewState(scrollOffset: 812.5, selection: SourceRange(4, 9)),
    );
    final json = jsonDecode(jsonEncode(ws.toJson()));
    final restored = Workspace.fromJson(json);
    expect(restored.toJson(), ws.toJson());
    expect(restored.current, CanvasDestination(VaultPath('c.canvas')));
    expect(restored.activeTab.canGoForward, isTrue);
    expect(
      restored.tabs[0].current.view,
      const EditorViewState(scrollOffset: 812.5, selection: SourceRange(4, 9)),
    );
    // Fresh ids: opening more pages never repeats one.
    final next = restored.openInNewTab().open(TagDestination('x'));
    final ids = [
      for (final t in next.tabs) ...[t.id, for (final e in t.history) e.id],
    ];
    expect(ids.toSet(), hasLength(ids.length));
  });

  test('every destination reads back; titles as the tabs show them', () {
    final all = <Destination>[
      Destination.home,
      NoteDestination(VaultPath('Folder/Note.md'), anchor: 'Heading#Sub'),
      CanvasDestination(VaultPath('Board.canvas')),
      FileDestination(VaultPath('img/photo.png')),
      const TagDestination('area/sub'),
    ];
    for (final d in all) {
      expect(Destination.fromJson(jsonDecode(jsonEncode(d.toJson()))), d);
    }
    expect([for (final d in all) d.title], ['Home', 'Note', 'Board', 'photo.png', '#area/sub']);
    expect(Destination.open(VaultPath('x.md'), VaultItemKind.note), isA<NoteDestination>());
    expect(Destination.open(VaultPath('x.canvas'), VaultItemKind.canvas), isA<CanvasDestination>());
    expect(Destination.open(VaultPath('x.pdf'), VaultItemKind.pdf), isA<FileDestination>());
  });

  test('JSON it cannot read gives a fresh workspace or drops what it cannot read', () {
    for (final bad in [
      null,
      42,
      'x',
      <String, Object?>{},
      {'tabs': 'no'},
      {'tabs': <Object?>[]},
    ]) {
      expect(currents(Workspace.fromJson(bad)), [Destination.home]);
    }
    final ws = Workspace.fromJson({
      'tabs': [
        {
          'history': [
            {
              'page': {'kind': 'home'},
            },
            {
              'page': {'kind': 'note', 'path': '../outside.md'},
            },
            {
              'page': {'kind': 'later', 'path': 'x'},
            },
            {
              'page': {'kind': 'note', 'path': 'a.md'},
              'view': {
                'scroll': -5,
                'selection': [9, 2],
              },
            },
          ],
        },
        {'history': <Object?>[]},
        {
          'history': [
            {
              'page': {'kind': 'tag', 'tag': 'todo'},
              'view': {'scroll': 30},
            },
          ],
          'forward': [
            {'page': 7},
          ],
        },
      ],
      'active': 12,
    });
    expect(currents(ws), [NoteDestination(VaultPath('a.md')), const TagDestination('todo')]);
    expect(ws.tabs[0].history, hasLength(2));
    expect(ws.tabs[0].current.view, EditorViewState.top);
    expect(ws.tabs[1].current.view.scrollOffset, 30);
    expect(ws.tabs[1].canGoForward, isFalse);
    expect(ws.current, const TagDestination('todo')); // the active index is clamped
  });

  group('file store', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('workspaces'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('saves per vault, reads back, and drops removed vaults', () async {
      final store = FileWorkspaceStore('${dir.path}/workspaces');
      expect(await store.load('a'), isNull);
      final ws = Workspace().open(NoteDestination(VaultPath('a.md')));
      await store.save('a', ws.toJson());
      await store.save('b', Workspace().toJson());
      expect(Workspace.fromJson(await store.load('a')).current, ws.current);
      await store.removeOthers(['a']);
      expect(await store.load('b'), isNull);
      expect(await store.load('a'), isNotNull);
      final names = Directory('${dir.path}/workspaces').listSync().map((e) => e.uri.pathSegments.last);
      expect(names, ['a.json']);
    });

    test('an unreadable file counts as none', () async {
      final store = FileWorkspaceStore(dir.path);
      File('${dir.path}/a.json').writeAsStringSync('{not json');
      expect(await store.load('a'), isNull);
    });
  });
}

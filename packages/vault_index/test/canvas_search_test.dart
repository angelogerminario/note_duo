import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/src/canvas_words.dart';
import 'package:vault_index/src/schema.dart';
import 'package:vault_index/src/sql.dart';
import 'package:vault_index/vault_index.dart';

import 'support.dart';
import 'vault_indexer_test.dart' show eventually, onEachSetup;

// Canvases in full-text search: their cards, labels and handwriting's text, kept in step as canvases
// change, move and go; filters apply to them as to notes.

String _canvas({List<Map<String, Object?>> nodes = const [], List<Map<String, Object?>> edges = const []}) =>
    jsonEncode({'nodes': nodes, 'edges': edges});

Map<String, Object?> _card(String text) => {
  'id': text.hashCode.toRadixString(16),
  'type': 'text',
  'text': text,
  'x': 0,
  'y': 0,
  'width': 100,
  'height': 50,
};

Map<String, Object?> _drawing(String? text) => {
  'id': 'd${text.hashCode}',
  'type': 'group',
  'label': 'Drawing',
  'x': 0,
  'y': 0,
  'width': 50,
  'height': 50,
  'noteduo': {
    'ink': {'v': 1, 'x': 0, 'y': 0, 'w': 50, 'h': 50, 'text': ?text, 'strokes': <Object>[]},
  },
};

final _plan = _canvas(
  nodes: [
    _card('Launch the **zebra** project'),
    {'id': 'g', 'type': 'group', 'label': 'Backlog lane', 'x': 0, 'y': 0, 'width': 400, 'height': 400},
    _drawing('buy giraffe food\ncall the vet'),
    {
      'id': 'p',
      'type': 'group',
      'label': 'Pages',
      'x': 0,
      'y': 0,
      'width': 595,
      'height': 842,
      'noteduo': {
        'pages': {'v': 1},
      },
    },
  ],
  edges: [
    {'id': 'e', 'fromNode': 'g', 'toNode': 'p', 'label': 'leads to okapi'},
  ],
);

void main() {
  test(
    'a canvas’s words: cards, group and edge labels, handwriting; not a drawing’s or the pages’ label',
    () {
      expect(canvasWords(_plan).split('\n'), [
        'Launch the **zebra** project',
        'Backlog lane',
        'buy giraffe food',
        'call the vet',
        'leads to okapi',
      ]);
      expect(canvasWords(_canvas(nodes: [_drawing(null)])), '');
      expect(canvasWords('not json'), '');
      expect(canvasWords('[1, 2]'), '');
    },
  );

  group('the index', () {
    late NoteIndex index;
    setUp(() {
      index = makeIndex([
        Note('Zoo.md', title: 'Zoo', body: 'The zebra and the giraffe.', tags: ['animals'], modified: 2),
      ]);
      index.upsertFile(p('Boards/Plan.canvas'), VaultItemKind.canvas, DateTime(2026), text: _plan);
    });
    List<String> search(String q) => paths(index.search(q, limit: 20).map((h) => h.path));

    test('finds canvases by their words, with notes', () {
      expect(search('zebra').toSet(), {'Zoo.md', 'Boards/Plan.canvas'});
      expect(search('vet'), ['Boards/Plan.canvas']);
      expect(search('okapi'), ['Boards/Plan.canvas']);
      expect(search('drawing'), isEmpty, reason: 'a drawing’s label isn’t a word of the canvas');
      expect(search('plan'), ['Boards/Plan.canvas'], reason: 'its name');
      final hit = index.search('vet', limit: 5).single;
      expect(hit.title, 'Plan');
      expect(hit.snippet, contains('vet'));
      expect(hit.matchRanges, isNotEmpty);
    });

    test('filters: path and file apply, tags and tasks leave canvases out, exclusions too', () {
      expect(search('zebra path:boards'), ['Boards/Plan.canvas']);
      expect(search('zebra file:plan'), ['Boards/Plan.canvas']);
      expect(search('zebra -path:boards'), ['Zoo.md']);
      expect(search('zebra tag:animals'), ['Zoo.md']);
      expect(search('zebra -tag:animals'), ['Boards/Plan.canvas']);
      expect(search('zebra task:'), isEmpty);
      expect(search('zebra -vet'), ['Zoo.md']);
    });

    test('changed, moved, removed', () {
      index.upsertFile(p('Boards/Plan.canvas'), VaultItemKind.canvas, DateTime(2026), text: _canvas());
      expect(search('vet'), isEmpty);
      index.upsertFile(p('Boards/Plan.canvas'), VaultItemKind.canvas, DateTime(2026), text: _plan);
      index.move(p('Boards'), p('Old Boards'));
      expect(search('vet'), ['Old Boards/Plan.canvas']);
      expect(index.search('vet', limit: 1).single.title, 'Plan');
      index.move(p('Old Boards/Plan.canvas'), p('Old Boards/Trip.canvas'));
      expect(search('trip'), ['Old Boards/Trip.canvas']);
      index.remove(p('Old Boards'));
      expect(search('vet'), isEmpty);
      expect(index.allIndexedPaths().map((p) => p.value), ['Zoo.md']);
    });
  });

  test('a canvas with pages is paper, and stays it when moved', () {
    final index = makeIndex([]);
    index.upsertFile(p('Plan.canvas'), VaultItemKind.canvas, DateTime(2026), text: _plan);
    index.upsertFile(p('Board.canvas'), VaultItemKind.canvas, DateTime(2026), text: _canvas());
    expect(paths(index.papers()), ['Plan.canvas']);
    index.move(p('Plan.canvas'), p('Old/Trip.canvas'));
    expect(paths(index.papers()), ['Old/Trip.canvas']);
    index.upsertFile(p('Old/Trip.canvas'), VaultItemKind.canvas, DateTime(2027), text: _canvas());
    expect(index.papers(), isEmpty);
  });

  test('an index from before reads its canvases again', () {
    final dir = Directory.systemTemp.createTempSync('vault_index_canvas_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = '${dir.path}/index.sqlite';
    final old = Sql.open(file)..migrate([schemaMigrations.first]);
    old.run(
      "INSERT INTO files VALUES ('Plan.canvas', 'plan.canvas', '', 'plan.canvas', 'plan', 'canvas', 1)",
    );
    old.run("INSERT INTO files VALUES ('a.png', 'a.png', '', 'a.png', 'a', 'image', 1)");
    old.close();
    final index = NoteIndex.open(file);
    expect(index.stamps().keys.map((p) => p.value), ['a.png'], reason: 'the canvas is read on the next scan');
    index.close();
  });

  onEachSetup((make) {
    test('the indexer reads canvases and follows their changes', () async {
      final f = await make({'Plan.canvas': _plan, 'Zoo.md': 'Zebras'});
      await f.indexer.start();
      expect(await f.hits('vet'), ['Plan.canvas']);
      await f.write('Plan.canvas', _canvas(nodes: [_drawing('call the dentist')]));
      await f.vault.pollNow();
      expect(await eventually(() async => _same(await f.hits('dentist'), ['Plan.canvas'])), isTrue);
      expect(await f.hits('vet'), isEmpty);
    });
  });
}

bool _same(List<String> a, List<String> b) => a.join('\n') == b.join('\n');

import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

/// A board as the Kanban plugin writes it.
const board = '''---

kanban-plugin: board

---

## To Do

- [ ] Write the spec
- [ ] A card over
    two lines ^card1


## Doing (2)

- [ ] Build it<br>with care


## Done

**Complete**
- [x] Set up the project


***

## Archive

- [x] An old card

%% kanban:settings
```
{"kanban-plugin":"board","lane-width":300,"new-card-insertion-method":"prepend"}
```
%%''';

String apply(String text, List<TextEdit> edits) => EditResult(edits, SourceRange.at(0)).applyTo(text);

List<String> titles(String text) => [for (final l in parseKanban(text).lanes) l.title];

List<List<String>> cards(String text) => [
  for (final l in parseKanban(text).lanes) [for (final c in l.cards) c.text],
];

void main() {
  group('the mark', () {
    test('kanban-plugin: board (any case; basic, list and table too) marks a board', () {
      expect(isKanbanBoard(board), isTrue);
      expect(isKanbanBoard('---\nkanban-plugin: Basic\n---\n'), isTrue);
      expect(isKanbanBoard('---\nkanban-plugin: table\n---\n'), isTrue);
      expect(isKanbanBoard('---\nkanban-plugin: nope\n---\n'), isFalse);
      expect(isKanbanBoard('---\ntags: [a]\n---\n## To Do\n'), isFalse);
      expect(isKanbanBoard('kanban-plugin: board\n'), isFalse);
    });
  });

  group('parseKanban', () {
    test('lanes: titles, most cards, the Complete mark; the archive is not one', () {
      final b = parseKanban(board);
      expect(titles(board), ['To Do', 'Doing', 'Done']);
      expect([for (final l in b.lanes) l.maxItems], [0, 2, 0]);
      expect([for (final l in b.lanes) l.complete], [false, false, true]);
      expect(b.archive!.cards.single.text, 'An old card');
      expect(b.cardCount, 4);
    });

    test('cards: more lines unindented, <br> a line break, the block id apart, the check mark', () {
      final b = parseKanban(board);
      expect(cards(board), [
        ['Write the spec', 'A card over\ntwo lines'],
        ['Build it\nwith care'],
        ['Set up the project'],
      ]);
      expect(b.lanes[0].cards[1].blockId, 'card1');
      expect(b.lanes[0].cards[1].range.of(board), '- [ ] A card over\n    two lines ^card1\n');
      expect(b.lanes[2].cards.single.checkedIn(board), isTrue);
      expect(b.lanes[0].cards[0].checkedIn(board), isFalse);
    });

    test('ranges: a lane from its heading to the next; the settings to the end', () {
      final b = parseKanban(board);
      expect(b.lanes[0].range.of(board), startsWith('## To Do\n\n- [ ] Write'));
      expect(b.lanes[0].range.of(board), endsWith('^card1\n\n\n'));
      expect(b.lanes[2].range.of(board), endsWith('project\n\n\n'));
      expect(b.archive!.range.of(board), startsWith('***\n\n## Archive'));
      expect(b.settings!.of(board), startsWith('%% kanban:settings'));
      expect(b.lanesEnd, board.indexOf('***'));
    });

    test('the settings: lane width, where new cards go, check boxes', () {
      final b = parseKanban(board);
      expect(b.laneWidth, 300);
      expect(b.prepends, isTrue);
      expect(b.showsCheckboxes, isFalse);
      final plain = parseKanban(newKanbanBoard);
      expect(plain.laneWidth, 272);
      expect(plain.prepends, isFalse);
      expect(plain.settings, isNull);
    });

    test('a new board: three lanes, the last marking its cards done', () {
      final b = parseKanban(newKanbanBoard);
      expect(isKanbanBoard(newKanbanBoard), isTrue);
      expect(titles(newKanbanBoard), ['To Do', 'Doing', 'Done']);
      expect(b.lanes.last.complete, isTrue);
      expect(b.cardCount, 0);
    });

    test('text before the first lane and between cards is no card; CRLF reads alike', () {
      const text = '---\nkanban-plugin: board\n---\nIntro\n\n## A\n\n- [ ] one\nA note\n- [ ] two\n';
      expect(cards(text), [
        ['one', 'two'],
      ]);
      expect(cards(text.replaceAll('\n', '\r\n')), [
        ['one', 'two'],
      ]);
    });
  });

  group('edits', () {
    test('a card added after the lane\'s last one, as the plugin writes it', () {
      const text = '---\n\nkanban-plugin: board\n\n---\n\n## A\n\n- [ ] one\n\n\n## B\n\n\n\n';
      final b = parseKanban(text);
      final once = apply(text, [addKanbanCard(text, b, b.lanes[0], 'two\nlines')]);
      expect(once, contains('- [ ] one\n- [ ] two\n    lines\n\n\n## B'));
      final b2 = parseKanban(once);
      final twice = apply(once, [addKanbanCard(once, b2, b2.lanes[1], 'first')]);
      expect(twice, endsWith('## B\n\n- [ ] first\n\n\n'));
    });

    test('first when asked to, whatever the board says: under the heading, or its Complete mark', () {
      const text =
          '---\n\nkanban-plugin: board\n\n---\n\n## A\n\n- [ ] one\n\n\n## Done\n\n**Complete**\n\n\n';
      final b = parseKanban(text);
      expect(
        apply(text, [addKanbanCard(text, b, b.lanes[0], 'new\nlines', first: true)]),
        contains('## A\n\n- [ ] new\n    lines\n- [ ] one\n\n\n## Done'),
      );
      final done = apply(text, [addKanbanCard(text, b, b.lanes[1], 'did', first: true)]);
      expect(done, endsWith('**Complete**\n- [x] did\n\n\n'));
      expect(cards(done)[1], ['did']);
    });

    test('first when the board prepends; checked in a lane marking cards done', () {
      final b = parseKanban(board);
      expect(
        apply(board, [addKanbanCard(board, b, b.lanes[0], 'New')]),
        contains('\n- [ ] New\n- [ ] Write'),
      );
      expect(apply(board, [addKanbanCard(board, b, b.lanes[2], 'Did')]), contains('- [x] Did\n- [x] Set up'));
    });

    test('a card at the end of a note with no last line ending', () {
      const text = '---\nkanban-plugin: board\n---\n## A';
      final b = parseKanban(text);
      expect(apply(text, [addKanbanCard(text, b, b.lanes[0], 'x')]), endsWith('## A\n- [ ] x\n'));
    });

    test('a card edited: its check mark, block id and indent kept', () {
      final b = parseKanban(board);
      final card = b.lanes[0].cards[1];
      final out = apply(board, [editKanbanCard(board, card, 'Three\nlines\nnow')]);
      expect(out, contains('- [ ] Three\n    lines\n    now ^card1\n\n\n## Doing'));
      const single = '---\nkanban-plugin: board\n---\n## A\n- [ ] one ^x1\n';
      final one = parseKanban(single).lanes[0].cards[0];
      expect(one.blockId, 'x1');
      expect(apply(single, [editKanbanCard(single, one, 'one\ntwo')]), endsWith('- [ ] one ^x1\n    two\n'));
      expect(cards(out)[0], ['Write the spec', 'Three\nlines\nnow']);
    });

    test('checked and open again; deleted', () {
      final card = parseKanban(board).lanes[0].cards[0];
      final checked = apply(board, [checkKanbanCard(card, true)]);
      expect(checked, contains('- [x] Write the spec'));
      expect(apply(board, [deleteKanbanCard(card)]), contains('## To Do\n\n- [ ] A card over'));
    });

    test('a deleted card put back is where it was, or in the first lane when its own is gone', () {
      for (final lane in parseKanban(board).lanes) {
        for (final (i, card) in lane.cards.indexed) {
          final source = card.range.of(board), without = apply(board, [deleteKanbanCard(card)]);
          final back = restoreKanbanCard(without, lane: lane.title, index: i, source: source)!;
          expect(cards(apply(without, [back])), cards(board));
        }
      }
      final gone = restoreKanbanCard(board, lane: 'Not there', index: 9, source: '- [ ] Back')!;
      expect(cards(apply(board, [gone])).first.last, 'Back');
      expect(restoreKanbanCard('text', lane: 'A', index: 0, source: '- [ ] Back'), isNull);
    });

    test('a card moved to another lane: into Done checked, out of it open', () {
      var b = parseKanban(board);
      final into = apply(board, moveKanbanCard(board, b, b.lanes[0].cards[0], b.lanes[2], 1)!);
      expect(cards(into), [
        ['A card over\ntwo lines'],
        ['Build it\nwith care'],
        ['Set up the project', 'Write the spec'],
      ]);
      expect(into, contains('- [x] Set up the project\n- [x] Write the spec\n'));
      final one = EditResult(
        moveKanbanCard(board, b, b.lanes[0].cards[0], b.lanes[2], 1)!,
        SourceRange.at(0),
      );
      final edit = one.coalesced(board)!;
      expect(board.replaceRange(edit.range.start, edit.range.end, edit.replacement), into);
      b = parseKanban(into);
      final out = apply(into, moveKanbanCard(into, b, b.lanes[2].cards[0], b.lanes[1], 0)!);
      expect(cards(out)[1], ['Set up the project', 'Build it\nwith care']);
      expect(out, contains('- [ ] Set up the project\n- [ ] Build it'));
    });

    test('a card moved within its lane; staying put is no edit', () {
      final b = parseKanban(board);
      final lane = b.lanes[0];
      final out = apply(board, moveKanbanCard(board, b, lane.cards[1], lane, 0)!);
      expect(cards(out)[0], ['A card over\ntwo lines', 'Write the spec']);
      expect(moveKanbanCard(board, b, lane.cards[0], lane, 0), isNull);
      expect(moveKanbanCard(board, b, lane.cards[1], lane, 1), isNull);
      expect(moveKanbanCard(board, b, lane.cards[1], lane, 5), isNull);
    });

    test('a card moved into an empty lane goes under its heading', () {
      final b = parseKanban(newKanbanBoard);
      final text = apply(newKanbanBoard, [addKanbanCard(newKanbanBoard, b, b.lanes[0], 'Job')]);
      final b2 = parseKanban(text);
      final out = apply(text, moveKanbanCard(text, b2, b2.lanes[0].cards[0], b2.lanes[1], 0)!);
      expect(out, contains('## To Do\n\n\n\n## Doing\n\n- [ ] Job\n\n\n## Done'));
    });

    test('a card archived: to the end of the archive, or into a new one after the lanes', () {
      final b = parseKanban(board);
      final out = apply(board, archiveKanbanCard(board, b, b.lanes[1].cards[0]));
      expect(parseKanban(out).archive!.cards.map((c) => c.text), ['An old card', 'Build it\nwith care']);
      final n = parseKanban(newKanbanBoard);
      final text = apply(newKanbanBoard, [addKanbanCard(newKanbanBoard, n, n.lanes[0], 'Old')]);
      final t = parseKanban(text);
      final archived = apply(text, archiveKanbanCard(text, t, t.lanes[0].cards[0]));
      expect(archived, endsWith('**Complete**\n\n\n***\n\n## Archive\n\n- [ ] Old\n'));
      expect(titles(archived), ['To Do', 'Doing', 'Done']);
      expect(parseKanban(archived).archive!.cards.single.text, 'Old');
    });

    test('a lane added after the others, before the archive; renamed with its most cards', () {
      final b = parseKanban(board);
      final out = apply(board, [addKanbanLane(board, b, 'Later\nmaybe')]);
      expect(out, contains('- [x] Set up the project\n\n\n## Later<br>maybe\n\n\n\n***'));
      expect(titles(out), ['To Do', 'Doing', 'Done', 'Later\nmaybe']);
      final renamed = apply(board, [renameKanbanLane(board, b.lanes[1], 'In progress')]);
      expect(renamed, contains('\n## In progress (2)\n'));
      expect(parseKanban(renamed).lanes[1].maxItems, 2);
      final first = apply('---\nkanban-plugin: board\n---\n', [
        addKanbanLane(
          '---\nkanban-plugin: board\n---\n',
          parseKanban('---\nkanban-plugin: board\n---\n'),
          'A',
        ),
      ]);
      expect(first, '---\nkanban-plugin: board\n---\n\n## A\n\n\n\n');
    });

    test('a lane moved first and last, deleted', () {
      final b = parseKanban(board);
      final first = apply(board, moveKanbanLane(board, b, b.lanes[2], 0)!);
      expect(titles(first), ['Done', 'To Do', 'Doing']);
      expect(cards(first)[0], ['Set up the project']);
      final last = apply(board, moveKanbanLane(board, b, b.lanes[0], 2)!);
      expect(titles(last), ['Doing', 'Done', 'To Do']);
      expect(last, contains('project\n\n\n## To Do\n\n- [ ] Write'));
      expect(parseKanban(last).archive!.cards.single.text, 'An old card');
      expect(moveKanbanLane(board, b, b.lanes[1], 1), isNull);
      expect(titles(apply(board, [deleteKanbanLane(b.lanes[1])])), ['To Do', 'Done']);
    });
  });
}

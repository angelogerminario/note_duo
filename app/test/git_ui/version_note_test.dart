import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/git_ui/changed_text.dart';
import 'package:note_duo/git_ui/history_timeline.dart';
import 'package:note_duo/git_ui/text_compare.dart';
import 'package:note_duo/git_ui/version_note.dart';
import 'package:sync/sync.dart';

import 'fake_sync.dart';

// What the version history shows of two versions, and how it goes through them.

String lines(int from, int to) => [for (var i = from; i < to; i++) 'line $i\n'].join();

FileVersion version(int n) => FileVersion(
  CommitSummary(
    id: GitId('$n'.padLeft(40, 'a')),
    summary: '',
    message: '',
    date: DateTime(2026, 11, 24, 10).subtract(Duration(hours: n)),
    authorName: 'Octo',
    device: 'Mac',
    parentCount: 1,
  ),
  GitId('$n'.padLeft(40, 'b')),
  'Note.md',
);

/// Reads that wait until let go, and what was asked for.
final class SlowSync extends FakeSync {
  SlowSync() : super(state());

  final asked = <GitId>[];
  final gate = Completer<void>();
  GitId? broken;

  @override
  Future<Uint8List> content(FileVersion version) async {
    asked.add(version.blob);
    await gate.future;
    if (version.blob == broken) throw StateError('gone');
    return super.content(version);
  }
}

void main() {
  test('long stretches the same are folded, opened by their first line', () {
    final changes = TextChanges.between(
      '${lines(0, 40)}old\n${lines(40, 44)}',
      '${lines(0, 40)}new\n${lines(40, 44)}',
    );
    final rows = noteRows(changes, marks: true);
    expect((rows.first as FoldRow).count, 37);
    expect(rows, hasLength(1 + 3 + 2 + 4), reason: 'three lines before, both versions, the short rest');
    expect(noteRows(changes, marks: true, open: {0}), hasLength(changes.lines.length));
  });

  test('without the marks it is the note as it was; one with no change is whole', () {
    final changes = TextChanges.between('a\nb\nc\n', 'a\nB two\nc\n');
    final rows = noteRows(changes, marks: false).cast<LineRow>();
    expect([for (final r in rows) r.line.pieces.map((p) => p.text).join()], ['a', 'B two', 'c']);
    expect(rows.every((r) => r.line.kind == TextChangeKind.same), isTrue);
    expect(
      noteRows(TextChanges.between(lines(0, 50), lines(0, 50)), marks: true).whereType<FoldRow>(),
      isEmpty,
    );
  });

  test('properties and code are shown as written', () {
    const note = '---\n# a comment\n---\n# Title\n```\n# not a title\n```\n- item\n';
    expect(rawLines(TextChanges.between(note, note).lines), [
      true, true, true, false, true, true, true, false, //
    ]);
  });

  test('compared off this isolate; what isn’t text says so', () async {
    const compare = TextCompare();
    final changes = await compare.versions(utf8.encode('one two'), utf8.encode('one three'));
    expect((changes!.added, changes.removed), (1, 1));
    expect(await compare.versions(null, Uint8List.fromList([0xff, 0xfe, 0])), isNull);
    expect((await compare.versions(null, utf8.encode('all of it')))!.isEmpty, isTrue);
    final parts = await compare.conflict('a\nb\n', 'a\nc\n');
    expect([for (final (_, changes) in parts) changes != null], [false, true]);
  });

  group('the timeline', () {
    late SlowSync sync;
    late HistoryTimeline timeline;
    final versions = [for (var n = 0; n < 9; n++) version(n)];
    setUp(() {
      sync = SlowSync();
      sync.history['Note.md'] = versions;
      sync.texts['Note.md'] = 'now';
      for (final (i, v) in versions.indexed) {
        sync.blobs[v.blob] = 'word ' * (20 - i);
      }
      timeline = HistoryTimeline(sync: sync, compare: const TextCompare.inline(), path: 'Note.md');
    });

    test('sliding past many reads the one it stops at, and shows no other', () async {
      final seen = <HistoryStep>{};
      timeline.addListener(() => seen.add(timeline.shown?.step ?? timeline.steps[1]));
      await timeline.load();
      for (var i = 0; i < 6; i++) {
        timeline.move(1);
      }
      final asked = {...sync.asked};
      expect(asked.length, lessThan(5));
      sync.gate.complete();
      await pumpEventQueue();
      expect(timeline.shown!.step, timeline.selected);
      expect(timeline.versionOf(timeline.selected!), versions[6]);
      expect(seen, {timeline.steps[1], timeline.selected});
      expect(timeline.steps.every((s) => timeline.amountOf(s) != null), isTrue);
      timeline.dispose();
    });

    test('a version that can’t be read says so; the others still show', () async {
      sync
        ..broken = versions[3].blob
        ..gate.complete();
      await timeline.load();
      timeline.select(timeline.steps[4]);
      await pumpEventQueue();
      expect(timeline.shown!.error, isA<StateError>());
      timeline.select(timeline.steps[6]);
      await pumpEventQueue();
      expect(timeline.shown!.error, isNull);
      expect(timeline.amountOf(timeline.steps[6]), (added: 1, removed: 0, other: false));
      timeline.dispose();
    });

    test('closed while it reads: nothing more happens', () async {
      await timeline.load();
      timeline.dispose();
      sync.gate.complete();
      await pumpEventQueue();
      expect(sync.asked.toSet().length, lessThan(5));
    });
  });
}

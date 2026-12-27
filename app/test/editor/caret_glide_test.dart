// The caret glides to its next place and height, goes with its line at once when only the page moves,
// and ends exactly at its place.
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart' show Motion;
import 'package:note_duo/editor/caret_speed.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/services/device_preferences.dart';
import 'package:vault/vault.dart';

import 'caret_place.dart';
import 'support.dart';

const _note = '# Title\n\nSome text\nmore text\n\n| a | b |\n| --- | --- |\n| one | two |\n\nThe end';

Future<void> _wait(WidgetTester t, double part) => t.pump(Motion.caret * part);

void main() {
  /// [move] takes the caret from [from] to [to]: it starts where it was, is between the two on its way
  /// and ends at its place.
  void glides(String what, int from, int to) => editorTest('it glides $what', _note, (t, h) async {
    final e = h.editor;
    await caretAt(t, e, to);
    final there = await drawnCaret(t);
    await caretAt(t, e, from);
    final here = await drawnCaret(t);
    e.select(TextSel.collapsed(to));
    await t.pump();
    // The lines may change as the caret leaves them (a heading's marks): near enough at the start.
    expect((caretNow(t)!.topLeft - here.topLeft).distance, lessThan(1));
    expect(caretNow(t)!.height, moreOrLessEquals(here.height, epsilon: 0.6));
    var left = (here.topLeft - there.topLeft).distance;
    for (var i = 0; i < 4; i++) {
      await _wait(t, 0.2);
      final now = caretNow(t)!, more = (now.topLeft - there.topLeft).distance;
      expect(more, lessThan(left), reason: 'nearer at each frame');
      expect(more, greaterThan(0));
      expect(now.height, inInclusiveRange(_low(here, there), _high(here, there)));
      left = more;
    }
    expectSameCaret(await drawnCaret(t), there, 'the end');
  });

  final some = _note.indexOf('Some'), one = _note.indexOf('one');
  glides('along a line', some, some + 6);
  glides('to a line under it', some, _note.indexOf('more') + 3);
  glides('into a heading, growing', some + 4, 7);
  glides('onto an empty line', some, some - 1);
  glides('into a table', some, one);
  glides('from cell to cell', one, _note.indexOf('two') + 2);
  glides('out of a table', one, _note.indexOf('The end'));

  editorTest('it glides at Return', 'one\ntwo', (t, h) async {
    final e = h.editor;
    await caretAt(t, e, 3);
    final before = await drawnCaret(t);
    await send(t, e, insert(e, '\n'));
    expectSameCaret(caretNow(t)!, before, 'the first frame');
    await _wait(t, 0.3);
    expect(caretNow(t)!.top, greaterThan(before.top));
    expect((await drawnCaret(t)).top, greaterThan(before.top + before.height / 2));
  });

  editorTest('it keeps up with fast typing', 'x', (t, h) async {
    final e = h.editor;
    await caretAt(t, e, 1);
    var last = (await drawnCaret(t)).left;
    for (var i = 0; i < 20; i++) {
      await send(t, e, insert(e, 'a'));
      await t.pump(const Duration(milliseconds: 30));
      final now = caretNow(t)!.left, place = e.caretRect(e.doc.selection.head)!.left;
      expect(now, greaterThanOrEqualTo(last));
      expect(now, lessThanOrEqualTo(place));
      expect(place - now, lessThan(40), reason: 'about two letters behind at most');
      last = now;
    }
    final place = e.caretRect(e.doc.selection.head)!.left;
    expect((await drawnCaret(t)).center.dx, moreOrLessEquals(place, epsilon: 0.6));
  });

  editorTest(
    'with Reduce Motion it is there at once',
    _note,
    (t, h) async {
      final e = h.editor;
      await caretAt(t, e, some);
      await caretAt(t, e, some + 6);
      final first = caretNow(t)!;
      expectSameCaret(first, await drawnCaret(t), 'the first frame');
      expect(first.center.dx, moreOrLessEquals(e.caretRect(some + 6)!.left, epsilon: 0.6));
    },
    wrap: (editor) => Builder(
      builder: (context) =>
          MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: editor),
    ),
  );

  for (final speed in CaretSpeed.values) {
    editorTest(
      'the speed ${speed.label}: it is there in ${speed.time.inMilliseconds} ms',
      _note,
      (t, h) async {
        final e = h.editor;
        await caretAt(t, e, some);
        await t.pump(const Duration(seconds: 1));
        final here = caretNow(t)!;
        e.select(TextSel.collapsed(some + 6));
        await t.pump();
        final first = caretNow(t)!;
        if (speed != CaretSpeed.instant) {
          expectSameCaret(first, here, 'the first frame');
          await t.pump(speed.time * 0.6);
          expect(caretNow(t)!.left, greaterThan(here.left));
          expect(caretNow(t)!.center.dx, lessThan(e.caretRect(some + 6)!.left - 0.1));
          await t.pump(speed.time * 0.5);
        }
        expect(caretNow(t)!.center.dx, moreOrLessEquals(e.caretRect(some + 6)!.left, epsilon: 0.6));
      },
      overrides: [
        preferencesStoreProvider.overrideWith(
          (ref) async => MemoryPreferencesStore({'editor.caretSpeed': speed.name}),
        ),
      ],
    );
  }

  editorTest('a scroll takes it along at once, as it glides too', 'a\nb\nc\n${'line\n' * 60}', (t, h) async {
    final e = h.editor;
    await caretAt(t, e, 5);
    final before = await drawnCaret(t);
    h.scroll.jumpTo(30);
    await t.pump();
    expectSameCaret(caretNow(t)!, before.translate(0, -30), 'at rest');
    e.select(TextSel.collapsed(20), reveal: false);
    await t.pump();
    await _wait(t, 0.3);
    final gliding = caretNow(t)!;
    h.scroll.jumpTo(40);
    await t.pump();
    expectSameCaret(caretNow(t)!, gliding.translate(0, -10), 'gliding');
  });

  editorTest('its line moved by a change over it: it goes along at once', 'a\nb', (t, h) async {
    final e = h.editor;
    await caretAt(t, e, 3);
    final before = await drawnCaret(t);
    await h.fs.write(EditorHarness.path.toString(), utf8.encode('more\na\nb'));
    await h.vault.pollNow();
    for (var i = 0; i < 4; i++) {
      await t.pump();
    }
    expect(e.doc.text, 'more\na\nb');
    final after = caretNow(t)!;
    expect(after.top, greaterThan(before.top + before.height / 2));
    expectSameCaret(after, await drawnCaret(t), 'no glide');
  });

  editorTest('after a selection it comes back at its place', _note, (t, h) async {
    final e = h.editor;
    await caretAt(t, e, some);
    await drawnCaret(t);
    e.select(TextSel(some, some + 4));
    await t.pump();
    expect(caretNow(t), isNull);
    e.select(TextSel.collapsed(some + 9));
    await t.pump();
    expectSameCaret(caretNow(t)!, await drawnCaret(t), 'the first frame');
  });

  final wide = List.filled(12, 'averyveryverylongword');
  final table = '| ${wide.join(' | ')} |\n|${' --- |' * wide.length}\n| ${wide.join(' | ')} |\n\nend';
  editorTest('a table scrolled sideways takes it along', table, (t, h) async {
    await caretAt(t, h.editor, 4);
    final before = await drawnCaret(t);
    final sideways = t.state<ScrollableState>(
      find.descendant(of: find.byKey(const ValueKey('table-scroll')), matching: find.byType(Scrollable)),
    );
    sideways.position.jumpTo(25);
    await t.pump();
    expectSameCaret(caretNow(t)!, before.translate(-25, 0), 'scrolled');
  });
}

double _low(Rect a, Rect b) => (a.height < b.height ? a.height : b.height) - 0.6;
double _high(Rect a, Rect b) => (a.height > b.height ? a.height : b.height) + 0.6;

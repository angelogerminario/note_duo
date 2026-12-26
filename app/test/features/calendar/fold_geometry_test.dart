// The fold between the strip of days and the month as numbers: its heights, rows, columns and
// resting places.
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/calendar/cal_state.dart' show Fold;
import 'package:note_duo/features/calendar/fold_geometry.dart';
import 'package:note_duo/features/calendar/time_grid.dart' show TimeGrid;

const phoneSpec = TileSpec(phone: true, label: 10, date: 14);
const wideSpec = TileSpec(phone: false, label: 10, date: 14);

void main() {
  test('a phone\'s "+N" stands clear of its number and of the tile\'s edge', () {
    const tile = Size(52, 66);
    final more = phoneSpec.moreIn(tile);
    expect(more.left, greaterThan(phoneSpec.badgeIn(tile).right));
    expect(more.right, lessThan(tile.width - 1));
  });

  group('FoldMorph', () {
    const frame = FoldFrame(width: 402, full: 600, header: 24, spec: phoneSpec);
    // November 2026: Monday 26 October to Sunday 6 December, six weeks; the 27th in the fifth.
    final m = frame.of(DateTime(2026, 11), 4);

    test("folded it is the strip's height, open the month's; it grows the whole way", () {
      expect(m.heightAt(0), closeTo(frame.strip, 1e-9));
      expect(m.heightAt(1), closeTo(600, 1e-9));
      for (var t = 0.0; t < 1; t += 0.05) {
        expect(m.heightAt(t + 0.05), greaterThan(m.heightAt(t)));
      }
    });

    test('folded only its row shows, in the strip; open every row is a cell under the weekdays', () {
      final strip = m.tileRect(4, 0, 0);
      expect(strip.top, closeTo(frame.pad, 1e-9));
      expect(strip.height, closeTo(phoneSpec.stripHeight, 1e-9));
      expect(m.rowTop(3, 0) + m.pitch(0), lessThanOrEqualTo(m.gridTop(0) + 1e-9), reason: 'above it');
      expect(m.tileRect(5, 0, 0).top, greaterThanOrEqualTo(m.heightAt(0)), reason: 'below it');
      expect(m.rowTop(0, 1), closeTo(24, 1e-9));
      expect(m.rowTop(5, 1) + m.pitch(1), closeTo(600, 1e-9), reason: 'the last row reaches the end');
      final open = m.tileRect(4, 6, 1);
      expect(open.right, closeTo(402 - phoneSpec.monthEdge - phoneSpec.monthGap / 2, 1e-9));
      expect(open.height, closeTo(576 / 6 - phoneSpec.monthGap, 1e-9));
    });

    test('the last row always fills the box (nothing shows under it)', () {
      for (var t = 0.0; t <= 1; t += 0.1) {
        final end = m.rowTop(5, t) + m.pitch(t);
        expect(end, greaterThanOrEqualTo(m.heightAt(t) - (1 - t) * frame.pad - 1e-6));
      }
    });

    test('tAt is heightAt backwards; slope is its rate', () {
      for (final t in [0.0, 0.1, 0.33, 0.5, 0.9, 1.0]) {
        expect(m.tAt(m.heightAt(t)), closeTo(t, 1e-6));
      }
      expect(m.tAt(0), 0);
      expect(m.tAt(10000), 1);
      expect(m.slope(0.5), closeTo((m.heightAt(0.51) - m.heightAt(0.49)) / 0.02, 1e-6));
    });

    test("over a week's hours the strip's columns are the week's", () {
      const aligned = FoldFrame(
        width: 900,
        full: 600,
        header: 30,
        spec: wideSpec,
        gutter: TimeGrid.gutter,
        aligned: 1,
      );
      final a = aligned.of(DateTime(2026, 11), 4);
      expect(a.left(0), TimeGrid.gutter);
      expect(a.column(0), closeTo((900 - TimeGrid.gutter) / 7, 1e-9));
      expect(a.left(1), wideSpec.monthEdge, reason: 'the month takes the whole width');
    });

    test('a row off its columns: the month slides onto them with it, its days reflowing', () {
      final off = frame.of(DateTime(2026, 11), 4, lead: -3);
      // Folded, where the strip stood: three days left, the next week's first days after it in
      // its run.
      expect(off.dayRect(4, 3, 0).left, closeTo(m.tileRect(4, 0, 0).left, 1e-9));
      expect(off.dayRect(4, 7, 0), m.tileRect(4, 4, 0));
      expect(off.daysInView(0), [3, 4, 5, 6, 7, 8, 9]);
      // Open, each day in its cell, nothing beside.
      for (var c = 0; c < 7; c++) {
        expect(off.dayRect(2, c, 1), m.tileRect(2, c, 1));
      }
      expect(off.daysInView(1), [0, 1, 2, 3, 4, 5, 6]);
      // Between, every row as far along, the days at a row's end in the next one's start.
      final mid = off.dayRect(4, 3, 0.5), from = off.dayRect(4, 3, 0), to = off.dayRect(4, 3, 1);
      expect(mid.left, inExclusiveRange(from.left, to.left));
      expect(off.dayRect(2, 3, 0.5).left, mid.left);
      expect(off.daysInView(0.5), [1, 2, 3, 4, 5, 6, 7, 8]);
      // The weekdays over their days in the line, sliding with them.
      expect(off.labelRect(3, 0).center.dx, closeTo(m.labelRect(0, 0).center.dx, 1e-9));
      expect(off.labelRect(0, 0, k: 1).center.dx, closeTo(m.labelRect(4, 0).center.dx, 1e-9));
      expect(
        off.labelRect(2, 0.5).left - m.labelRect(2, 0.5).left,
        closeTo(off.dayRect(4, 2, 0.5).left - m.tileRect(4, 2, 0.5).left, 1e-9),
      );
    });

    test('weeks and their months', () {
      expect(monthWeeks(DateTime(2026, 11)), (first: DateTime(2026, 10, 26), rows: 6));
      expect(monthWeeks(DateTime(2027, 2)), (first: DateTime(2027, 2), rows: 4));
      expect(weekRowOf(DateTime(2026, 11), DateTime(2026, 11, 27)), 4);
      expect(monthOfWeek(DateTime(2026, 11, 30)), DateTime(2026, 12), reason: 'most of its days');
      expect(monthOfWeek(DateTime(2026, 10, 26)), DateTime(2026, 10));
    });

    test("a tile's dots and pills stay inside it; its room counts whole pills", () {
      final s0 = m.tileSize(0), s1 = m.tileSize(1), tile0 = Offset.zero & s0, tile1 = Offset.zero & s1;
      for (var i = 0; i < 3; i++) {
        expect(tile0.intersect(phoneSpec.dotIn(s0, i, 3)), phoneSpec.dotIn(s0, i, 3));
      }
      final room = phoneSpec.room(s1.height);
      expect(room, greaterThan(0));
      expect(phoneSpec.pillIn(s1, room - 1).bottom, lessThanOrEqualTo(tile1.bottom));
      expect(phoneSpec.pillIn(s1, room).bottom, greaterThan(tile1.bottom));
    });

    test('a release rests where it was flicked, else on the nearer end (by its height)', () {
      expect(m.openness(0), 0);
      expect(m.openness(1), 1);
      expect(m.openness(0.5), lessThan(0.5), reason: 'the rows grow and come in as it opens');
      expect(FoldMorph.settle(0.2, 900), Fold.full);
      expect(FoldMorph.settle(0.8, -900), Fold.strip);
      expect(FoldMorph.settle(0.6, 0), Fold.full);
      expect(FoldMorph.settle(0.4, 0), Fold.strip);
    });
  });
}

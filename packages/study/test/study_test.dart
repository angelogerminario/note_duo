import 'dart:math' as math;

import 'package:study/study.dart';
import 'package:test/test.dart';

CardRecord record(String letters, [DateTime? at]) =>
    CardRecord.fromJson({'answers': letters, if (at != null) 'at': at.toIso8601String()});

void main() {
  final t0 = DateTime.utc(2026, 12, 17, 14);

  group('CardRecord', () {
    test('a fresh card is ½; one Right ¼, one Wrong ¾; the last answers count most', () {
      expect(const CardRecord().missScore, 0.5);
      expect(record('r').missScore, closeTo(0.25, 1e-9));
      expect(record('w').missScore, closeTo(0.75, 1e-9));
      expect(record('a').missScore, closeTo(0.5, 1e-9));
      // The same answers, the last one deciding which side it leans.
      expect(record('wwwr').missScore, lessThan(record('rrrw').missScore + 0.5));
      expect(record('rrrw').missScore, greaterThan(record('wrrr').missScore));
      expect(record('rrrrrrrrrrrr').missScore, lessThan(WeakFirstPicker.floor));
      expect(record('wwwwwwwwwwww').missScore, greaterThan(1 - WeakFirstPicker.floor));
    });

    test('standings', () {
      expect(const CardRecord().standing, CardStanding.fresh);
      expect(record('rrr').standing, CardStanding.known);
      expect(record('aaa').standing, CardStanding.shaky);
      expect(record('www').standing, CardStanding.missed);
    });

    test('keeps the last 12 answers and when the last came', () {
      var r = const CardRecord();
      for (var i = 0; i < 15; i++) {
        r = r.adding(i.isEven ? StudyAnswer.wrong : StudyAnswer.right, t0.add(Duration(minutes: i)));
      }
      expect(r.answers, hasLength(CardRecord.kept));
      expect(r.answers.last, StudyAnswer.wrong);
      expect(r.at, t0.add(const Duration(minutes: 14)));
      expect(r.count(StudyAnswer.wrong), 6);
    });

    test('reads back what it writes; unknown letters and bad times are skipped', () {
      final r = record('wra', t0);
      expect(CardRecord.fromJson(r.toJson()), r);
      expect(r.toJson(), {'answers': 'wra', 'at': '2026-12-17T14:00:00.000Z'});
      final odd = CardRecord.fromJson({'answers': 'wxr?', 'at': 'yesterday', 'more': 1});
      expect(odd.answers, [StudyAnswer.wrong, StudyAnswer.right]);
      expect(odd.at, isNull);
      expect(CardRecord.fromJson('nonsense').isFresh, isTrue);
    });

    test("a record line's fields read back as the record, to the second", () {
      final at = DateTime.utc(2026, 12, 17, 14, 2, 11, 456);
      final r = const CardRecord()
          .adding(StudyAnswer.wrong, at)
          .adding(StudyAnswer.right, at.add(const Duration(days: 1)));
      final fields = r.toFields();
      expect(fields.keys.toList(), [
        for (final k in CardRecord.fieldNames)
          if (fields.containsKey(k)) k,
      ]);
      expect(fields['answers'], 'wr');
      expect(fields['at'], '2026-12-18T14:02:11Z');
      expect(fields['phase'], r.schedule!.phase.name);
      expect(fields.values.every((v) => !v.contains(' ')), isTrue);
      final back = CardRecord.fromFields(fields);
      expect(back.answers, r.answers);
      expect(back.at, DateTime.utc(2026, 12, 18, 14, 2, 11));
      expect(back.schedule!.due.difference(r.schedule!.due).inSeconds.abs(), lessThan(1));
      expect(back.schedule!.stability, r.schedule!.stability);
      expect(back.schedule!.difficulty, r.schedule!.difficulty);
      expect(back.toFields(), fields);
    });

    test('a new card has no fields; bad fields read as none; unknown ones are kept', () {
      expect(const CardRecord().toFields(), isEmpty);
      expect(CardRecord.fromFields(const {}).isFresh, isTrue);
      final odd = CardRecord.fromFields(const {
        'answers': 'rxw',
        'at': 'soon',
        'due': 'never',
        'phase': 'review',
      });
      expect(odd.answers, [StudyAnswer.right, StudyAnswer.wrong]);
      expect(odd.at, isNull);
      expect(odd.schedule, isNull);
      final written = record('r', t0).writtenOver(const {'answers': 'w', 'tag': 'x', 'step': '0'});
      expect(written, {'tag': 'x', 'answers': 'r', 'at': '2026-12-17T14:00:00Z'});
    });
  });

  group('StudyRecords', () {
    test('an answer goes to its deck and card, by the front trimmed', () {
      final r = const StudyRecords()
          .answered('Deck.md', ' Hello ', StudyAnswer.wrong, t0)
          .answered('Deck.md', 'Hello', StudyAnswer.right, t0.add(const Duration(seconds: 5)));
      expect(r.of('Deck.md', 'Hello').answers, [StudyAnswer.wrong, StudyAnswer.right]);
      expect(r.of('Other.md', 'Hello').isFresh, isTrue);
      expect(StudyRecords.fromJson(r.toJson()).of('Deck.md', 'Hello'), r.of('Deck.md', 'Hello'));
      expect(r.toJson()['version'], 1);
    });

    test('a deck taken out leaves none behind', () {
      final r = const StudyRecords().answered('D.md', 'Old', StudyAnswer.wrong, t0);
      expect(r.withoutDeck('D.md').decks, isEmpty);
      expect(r.withoutDeck('D.md').toJson()['decks'], isEmpty);
      expect(r.withoutDeck('E.md'), same(r));
    });

    test('a deck moved, or its folder, takes its records along', () {
      final r = const StudyRecords()
          .answered('A/Deck.md', 'Q', StudyAnswer.right, t0)
          .answered('B.md', 'Q', StudyAnswer.wrong, t0);
      expect(r.following('A/Deck.md', 'C/Deck.md')!.decks.keys, unorderedEquals(['C/Deck.md', 'B.md']));
      expect(r.following('A', 'Z')!.decks.keys, unorderedEquals(['Z/Deck.md', 'B.md']));
      expect(r.following('Ab', 'Z'), isNull);
    });

    test('two copies merge card by card, the one answered last winning', () {
      final ours = StudyRecords({
        'D.md': {'One': record('w', t0), 'Two': record('r', t0.add(const Duration(hours: 1)))},
      });
      final theirs = StudyRecords({
        'D.md': {'One': record('wr', t0.add(const Duration(minutes: 1))), 'Two': record('ww', t0)},
        'E.md': {'X': record('a', t0)},
      });
      final merged = StudyRecords.merge(ours, theirs);
      expect(merged.of('D.md', 'One').answers.length, 2);
      expect(merged.of('D.md', 'Two').answers, [StudyAnswer.right]);
      expect(merged.of('E.md', 'X').answers, [StudyAnswer.almost]);
    });

    test('anything unreadable reads as none', () {
      expect(StudyRecords.fromJson(null).decks, isEmpty);
      expect(StudyRecords.fromJson({'decks': 3}).decks, isEmpty);
      expect(
        StudyRecords.fromJson({
          'decks': {'D.md': 'x', 'E.md': <String, Object?>{}},
        }).decks.keys,
        ['E.md'],
      );
    });
  });

  group('WeakFirstPicker', () {
    List<int> picks(int count, double Function(int) score, int n, {int seed = 1}) {
      final picker = WeakFirstPicker(count, random: math.Random(seed));
      return [for (var i = 0; i < n; i++) picker.next(score)!];
    }

    test('a missed card comes much more often than known ones', () {
      // Card 0 always Wrong, the 9 others always Right.
      final shown = picks(10, (i) => i == 0 ? 0.95 : 0.05, 2000);
      final weak = shown.where((c) => c == 0).length / shown.length;
      expect(weak, greaterThan(0.2)); // a tenth by chance alone
      for (var c = 1; c < 10; c++) {
        expect(shown.where((x) => x == c).length, greaterThan(20), reason: 'card $c still comes');
      }
    });

    test('no card waits much more than twice the deck', () {
      for (final count in [2, 3, 4, 7, 20]) {
        for (var seed = 0; seed < 5; seed++) {
          final shown = picks(count, (i) => i == 0 ? 1 : 0, count * 30, seed: seed);
          final last = <int, int>{};
          for (final (step, card) in shown.indexed) {
            final gap = step - (last[card] ?? -1);
            expect(gap, lessThanOrEqualTo(3 * count), reason: '$count cards, card $card at $step');
            last[card] = step;
          }
          expect(last.keys, hasLength(count));
        }
      }
    });

    test('a card just shown waits for others: two in a deck of 4 or more, one in 2 or 3', () {
      final big = picks(6, (i) => i == 0 ? 1 : 0, 500);
      for (var i = 2; i < big.length; i++) {
        expect(big[i], isNot(anyOf(big[i - 1], big[i - 2])));
      }
      final three = picks(3, (i) => i == 0 ? 1 : 0, 300);
      for (var i = 1; i < three.length; i++) {
        expect(three[i], isNot(three[i - 1]));
      }
      expect(picks(2, (_) => 0.5, 6), anyOf(equals([0, 1, 0, 1, 0, 1]), equals([1, 0, 1, 0, 1, 0])));
      expect(picks(1, (_) => 0.5, 3), [0, 0, 0]);
    });

    test('a finished card leaves the round; none is left once all are', () {
      final picker = WeakFirstPicker(4, random: math.Random(2));
      picker.finish(1);
      picker.finish(3);
      expect(picker.left, 2);
      final shown = [for (var i = 0; i < 40; i++) picker.next((_) => 0.5)!];
      expect(shown.toSet(), {0, 2});
      expect(
        shown.indexed.skip(1).every((e) => e.$2 != shown[e.$1 - 1]),
        isTrue,
        reason: 'never twice running',
      );
      picker.finish(0);
      expect(
        [picker.next((_) => 0.5), picker.next((_) => 0.5)],
        [2, 2],
        reason: 'the last one, again and again',
      );
      picker.finish(2);
      expect(picker.next((_) => 0.5), isNull);
    });

    test('the weight never goes under the floor and grows with the wait', () {
      expect(WeakFirstPicker.weightOf(0, 0, 10), WeakFirstPicker.floor);
      expect(WeakFirstPicker.weightOf(1, 10, 10), 2);
      expect(WeakFirstPicker.weightOf(0.5, 5, 10), closeTo(0.75, 1e-9));
    });
  });

  group('StudySession', () {
    List<CardRecord> fresh(int n) => List.filled(n, const CardRecord());

    test('in order: Almost and Right are done, Wrong comes back 3 cards later (internal 1371)', () {
      final s = StudySession(records: fresh(5), order: StudyOrder.inOrder);
      expect(s.current, 0);
      s.answer(StudyAnswer.wrong, t0); // 0 back after 1, 2
      expect(s.current, 1);
      s.answer(StudyAnswer.almost, t0); // 1 done for the round
      expect([s.current, s.left], [2, 4]);
      s.answer(StudyAnswer.right, t0);
      expect(s.current, 0);
      s.answer(StudyAnswer.almost, t0);
      expect([s.current, s.left], [3, 2]);
      s.answer(StudyAnswer.right, t0);
      s.answer(StudyAnswer.right, t0);
      expect(s.isDone, isTrue);
      expect(s.firstCount(StudyAnswer.right), 3);
      expect(s.firstCount(StudyAnswer.almost), 1);
      expect(s.firstCount(StudyAnswer.wrong), 1);
      expect(s.missed, [0, 1]);
      expect(s.answered, 6);
      expect(s.recordOf(0).answers, [StudyAnswer.wrong, StudyAnswer.almost]);
    });

    test('a preview is what the answer keeps: the same day the card comes back', () {
      final s = StudySession(records: fresh(2), order: StudyOrder.inOrder);
      final right = s.preview(StudyAnswer.right, t0);
      expect(right.schedule!.due.isAfter(t0.add(const Duration(days: 1))), isTrue);
      expect(s.preview(StudyAnswer.right, t0.add(const Duration(minutes: 1))), same(right));
      s.answer(StudyAnswer.right, t0.add(const Duration(minutes: 1)));
      expect(s.recordOf(0), same(right));
      // The next card's previews are its own.
      expect(s.preview(StudyAnswer.right, t0), isNot(same(right)));
    });

    test('shuffled goes through every card once', () {
      final s = StudySession(records: fresh(8), order: StudyOrder.shuffled, random: math.Random(3));
      final seen = <int>[];
      while (!s.isDone) {
        seen.add(s.current!);
        s.answer(StudyAnswer.right, t0);
      }
      expect(seen..sort(), List.generate(8, (i) => i));
    });

    test('weak first: the weakest first, a missed card back until Right or Almost, then it ends', () {
      // Card 3 missed before, the others known.
      final records = [
        record('rrr', t0),
        record('rrr', t0),
        record('rr', t0),
        record('www', t0),
        record('rrrr', t0),
      ];
      var firsts = 0;
      for (var seed = 0; seed < 50; seed++) {
        final s = StudySession(records: records, order: StudyOrder.weakFirst, random: math.Random(seed));
        if (s.current == 3) firsts++;
        var misses = 0;
        final shown = <int>[];
        while (!s.isDone) {
          final c = s.current!;
          shown.add(c);
          // Card 3 is Wrong its first two times, then Almost.
          final wrong = c == 3 && misses < 2;
          if (wrong) misses++;
          s.answer(
            wrong
                ? StudyAnswer.wrong
                : c == 3
                ? StudyAnswer.almost
                : StudyAnswer.right,
            t0,
          );
          expect(shown.length, lessThan(20));
        }
        expect(shown.where((c) => c == 3), hasLength(3), reason: 'seed $seed: $shown');
        expect(shown.toSet(), {0, 1, 2, 3, 4});
        expect(
          [s.left, s.missed],
          [
            0,
            [3],
          ],
        );
      }
      expect(firsts, greaterThan(15), reason: 'the missed card leads far more than a fifth of the time');
    });

    test('due: the cards given, in their order, like a queue', () {
      final s = StudySession(records: fresh(3), order: StudyOrder.due);
      expect(s.current, 0);
      s.answer(StudyAnswer.wrong, t0);
      s.answer(StudyAnswer.right, t0);
      s.answer(StudyAnswer.right, t0);
      expect(s.current, 0);
      s.answer(StudyAnswer.right, t0);
      expect(s.isDone, isTrue);
    });

    test('every answer moves the card on in its schedule', () {
      final s = StudySession(
        records: fresh(1),
        order: StudyOrder.inOrder,
        scheduler: const StudyScheduler(fuzz: false),
      );
      s.answer(StudyAnswer.right, t0);
      expect(s.recordOf(0).schedule?.phase, SchedulePhase.review);
      expect(s.recordOf(0).schedule!.due.isAfter(t0.add(const Duration(days: 1))), isTrue);
    });

    group('going back to the last card', () {
      final at = DateTime.utc(2026, 12, 22, 9), later = at.add(const Duration(minutes: 1));

      test('answered anew, its record has the new answer in place of the first, once', () {
        final session = StudySession(records: List.filled(3, const CardRecord()), order: StudyOrder.due);
        expect(session.canGoBack, isFalse, reason: 'nothing answered');
        session.answer(StudyAnswer.wrong, at);
        expect([session.current, session.left, session.canGoBack], [1, 3, true]);
        session.goBack();
        expect([session.current, session.left, session.answered, session.canGoBack], [0, 3, 0, false]);
        expect(session.recordOf(0).isFresh, isTrue);
        session.goBack();
        expect(session.current, 0, reason: 'one step only');
        session.answer(StudyAnswer.right, later);
        expect(session.recordOf(0).answers, [StudyAnswer.right]);
        expect([session.current, session.left], [1, 2], reason: 'the missed one is not in the queue twice');
        expect(session.firstCount(StudyAnswer.right), 1);
        expect(session.missed, isEmpty);
      });

      test('the same answer again keeps the same day', () {
        final session = StudySession(records: const [CardRecord()], order: StudyOrder.due)
          ..answer(StudyAnswer.right, at);
        final record = session.recordOf(0);
        session
          ..goBack()
          ..answer(StudyAnswer.right, later);
        expect(session.recordOf(0), record);
      });

      test("from the round's end; a card seen before keeps its first answer", () {
        final session = StudySession(records: const [CardRecord()], order: StudyOrder.inOrder)
          ..answer(StudyAnswer.wrong, at)
          ..answer(StudyAnswer.right, later);
        expect(session.isDone, isTrue);
        session.goBack();
        expect([session.isDone, session.current], [false, 0]);
        expect(session.recordOf(0).answers, [StudyAnswer.wrong]);
        expect(session.missed, [0]);
        session.answer(StudyAnswer.almost, later);
        expect(session.recordOf(0).answers, [StudyAnswer.wrong, StudyAnswer.almost]);
        expect(session.isDone, isTrue);
      });

      test('weak first: the finished card is in the round again', () {
        final session = StudySession(
          records: List.filled(3, const CardRecord()),
          order: StudyOrder.weakFirst,
          random: math.Random(4),
        );
        final card = session.current!;
        session.answer(StudyAnswer.right, at);
        expect(session.left, 2);
        session.goBack();
        expect([session.current, session.left], [card, 3]);
        final seen = <int>{};
        while (!session.isDone) {
          seen.add(session.current!);
          session.answer(StudyAnswer.right, at);
        }
        expect(seen, {0, 1, 2});
        expect([for (var i = 0; i < 3; i++) session.recordOf(i).answers.length], [1, 1, 1]);
      });
    });

    test('the weakest on top: by first answer, then by record, then the order', () {
      final session = StudySession(
        records: const [
          CardRecord(),
          CardRecord(answers: [StudyAnswer.right, StudyAnswer.right]),
          CardRecord(),
          CardRecord(),
        ],
        order: StudyOrder.due,
      );
      final at = DateTime.utc(2026, 12, 22);
      for (final answer in [StudyAnswer.right, StudyAnswer.right, StudyAnswer.almost, StudyAnswer.wrong]) {
        session.answer(answer, at);
      }
      session.answer(StudyAnswer.right, at); // the missed one, come back
      expect(session.isDone, isTrue);
      expect(session.weakestFirst, [3, 2, 0, 1]);
      expect([for (final i in session.weakestFirst.take(2)) session.firstAnswer(i)], [
        StudyAnswer.wrong,
        StudyAnswer.almost,
      ]);
      expect(session.missed.toSet(), session.weakestFirst.take(2).toSet());
    });

    test('which side comes first', () {
      expect(StudySession(records: fresh(3), order: StudyOrder.inOrder).backFirst, isFalse);
      expect(
        StudySession(records: fresh(3), order: StudyOrder.inOrder, side: StudySide.answer).backFirst,
        isTrue,
      );
      final mixed = StudySession(
        records: fresh(40),
        order: StudyOrder.inOrder,
        side: StudySide.mixed,
        random: math.Random(1),
      );
      final sides = <bool>{};
      while (!mixed.isDone) {
        sides.add(mixed.backFirst);
        mixed.answer(StudyAnswer.right, t0);
      }
      expect(sides, {true, false});
    });
  });
}

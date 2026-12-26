import 'package:study/study.dart';
import 'package:test/test.dart';

const scheduler = StudyScheduler(fuzz: false);

void main() {
  final t0 = DateTime.utc(2026, 12, 17, 14);

  CardRecord answered(List<StudyAnswer> answers, {DateTime? from, Duration every = Duration.zero}) {
    var record = const CardRecord();
    var at = from ?? t0;
    for (final a in answers) {
      record = record.adding(a, at, scheduler: scheduler);
      at = at.add(every);
    }
    return record;
  }

  group('StudyScheduler', () {
    test('a new card: Right is known for days, Wrong and Almost come back within the session', () {
      final right = scheduler.review(null, null, StudyAnswer.right, t0);
      expect(right.phase, SchedulePhase.review);
      expect(right.due.difference(t0).inDays, greaterThanOrEqualTo(1));
      final wrong = scheduler.review(null, null, StudyAnswer.wrong, t0);
      expect([wrong.phase, wrong.due], [SchedulePhase.learning, t0.add(StudyScheduler.step)]);
      final almost = scheduler.review(null, null, StudyAnswer.almost, t0);
      expect(almost.phase, SchedulePhase.learning);
      expect(almost.due.difference(t0), lessThan(const Duration(hours: 1)));
    });

    test('each Right on time waits longer; a Wrong brings a known card back soon', () {
      var record = answered([StudyAnswer.right]);
      final gaps = <Duration>[];
      for (var i = 0; i < 4; i++) {
        final at = record.schedule!.due;
        final next = record.adding(StudyAnswer.right, at, scheduler: scheduler);
        gaps.add(next.schedule!.due.difference(at));
        record = next;
      }
      for (var i = 1; i < gaps.length; i++) {
        expect(gaps[i], greaterThan(gaps[i - 1]), reason: '$gaps');
      }
      final at = record.schedule!.due;
      final missed = record.adding(StudyAnswer.wrong, at, scheduler: scheduler).schedule!;
      expect([missed.phase, missed.due], [SchedulePhase.relearning, at.add(StudyScheduler.step)]);
    });

    test('Almost waits less than Right', () {
      final base = answered([StudyAnswer.right]);
      final at = base.schedule!.due;
      final almost = base.adding(StudyAnswer.almost, at, scheduler: scheduler).schedule!.due;
      final right = base.adding(StudyAnswer.right, at, scheduler: scheduler).schedule!.due;
      expect(almost.isBefore(right), isTrue);
    });

    test('due cards: before the day ends, most overdue first, then up to 20 new in order', () {
      final now = DateTime(2026, 12, 17, 9); // local
      CardRecord dueAt(DateTime due) => CardRecord(
        answers: const [StudyAnswer.right],
        at: now.subtract(const Duration(days: 3)).toUtc(),
        schedule: CardSchedule(due: due.toUtc(), phase: SchedulePhase.review, stability: 3, difficulty: 5),
      );
      final records = [
        dueAt(DateTime(2026, 12, 17, 22)), // later today: due
        const CardRecord(), // new
        dueAt(DateTime(2026, 12, 15)), // overdue
        dueAt(DateTime(2026, 12, 18, 0, 1)), // tomorrow
        const CardRecord(), // new
      ];
      expect(StudyScheduler.dueCards(records, now), [2, 0, 1, 4]);
      expect(StudyScheduler.reviewCards(records, now), [2, 0]);
      expect(StudyScheduler.newCards(records), [1, 4]);
      const answered = CardRecord(answers: [StudyAnswer.right]);
      expect(StudyScheduler.dueCards([const CardRecord(), answered], now), [1, 0], reason: 'an old record');
      expect(StudyScheduler.nextDue(records, now), DateTime(2026, 12, 18, 0, 1).toUtc());
      expect(StudyScheduler.dueCards(List.filled(30, const CardRecord()), now), hasLength(20));
      expect(StudyScheduler.nextDue(const [CardRecord()], now), isNull);
    });
  });

  group('CardSchedule', () {
    test('written and read back with its record; a bad one is none', () {
      final record = answered([StudyAnswer.wrong, StudyAnswer.right], every: const Duration(minutes: 11));
      final back = CardRecord.fromJson(record.toJson());
      expect(back.schedule!.phase, record.schedule!.phase);
      expect(back.schedule!.due, record.schedule!.due);
      expect(back.schedule!.stability, closeTo(record.schedule!.stability!, 1e-4));
      expect(back.toJson(), record.toJson());
      for (final bad in [
        null,
        'x',
        <String, Object?>{},
        {'due': 'soon', 'phase': 'review'},
        {'due': '2026-12-17T00:00:00Z', 'phase': 'gone'},
      ]) {
        expect(CardSchedule.fromJson(bad), isNull, reason: '$bad');
      }
      expect(CardRecord.fromJson({'answers': 'r', 'schedule': 3}).schedule, isNull);
    });

    test('a record kept by a session goes into the deck as it is', () {
      final record = answered([StudyAnswer.right]);
      final records = const StudyRecords().withRecord('D.md', ' Hello ', record);
      expect(records.of('D.md', 'Hello'), record);
    });
  });
}

// Spaced repetition (internal 1323): when each card is due again, from FSRS (`package:fsrs`, the
// Free Spaced Repetition Scheduler), kept in the card's record (FILE_FORMATS.md).

import 'package:fsrs/fsrs.dart' as fsrs;

import 'study_record.dart';

/// Where a card is in its schedule ([StudyScheduler]).
enum SchedulePhase {
  /// New, or missed while new: back in [StudyScheduler.step].
  learning,

  /// Known: back in days, more the longer it is remembered.
  review,

  /// Missed after it was known: back in [StudyScheduler.step].
  relearning,
}

/// When a card is due next, and what the scheduler knows of it: [stability] (days until it is
/// 90% likely to be forgotten) and [difficulty] (1–10).
final class CardSchedule {
  const CardSchedule({required this.due, required this.phase, this.step, this.stability, this.difficulty});

  /// In UTC.
  final DateTime due;
  final SchedulePhase phase;

  /// The learning or relearning step it is on (none while in review).
  final int? step;
  final double? stability;
  final double? difficulty;

  Map<String, Object?> toJson() => {
    'due': due.toUtc().toIso8601String(),
    'phase': phase.name,
    'step': ?step,
    'stability': ?stability,
    'difficulty': ?difficulty,
  };

  /// Read back from [json]; null when it has no readable due time or phase.
  static CardSchedule? fromJson(Object? json) {
    if (json is! Map) return null;
    final due = switch (json['due']) {
      final String text => DateTime.tryParse(text)?.toUtc(),
      _ => null,
    };
    final phase = SchedulePhase.values.where((p) => p.name == json['phase']).firstOrNull;
    if (due == null || phase == null) return null;
    double? number(Object? n) => n is num && n.isFinite ? n.toDouble() : null;
    return CardSchedule(
      due: due,
      phase: phase,
      step: switch (json['step']) {
        final int step when step >= 0 => step,
        _ => null,
      },
      stability: number(json['stability']),
      difficulty: number(json['difficulty']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CardSchedule &&
      other.due == due &&
      other.phase == phase &&
      other.step == step &&
      other.stability == stability &&
      other.difficulty == difficulty;

  @override
  int get hashCode => Object.hash(due, phase, step, stability, difficulty);
}

/// FSRS with the app's settings (internal 1323): 90% remembered when a card comes back, one
/// [step] of learning and relearning (a missed card comes back within the session), answers
/// as Wrong → Again, Almost → Hard, Right → Good (FSRS's Easy is not asked).
final class StudyScheduler {
  /// With [fuzz], a card's days are spread a little, so cards learned together don't stay
  /// together (off in tests).
  const StudyScheduler({this.fuzz = true});

  final bool fuzz;

  /// A learning or relearning step: within it, a card is back in the same session.
  static const step = Duration(minutes: 10);

  /// A card's schedule after [answer] at [at], from its [schedule] (none: new) and its last
  /// answer's time [lastAt].
  CardSchedule review(CardSchedule? schedule, DateTime? lastAt, StudyAnswer answer, DateTime at) {
    final scheduler = fsrs.Scheduler(
      learningSteps: const [step],
      relearningSteps: const [step],
      enableFuzzing: fuzz,
    );
    final card = schedule == null
        ? fsrs.Card(cardId: 0, due: at.toUtc())
        : fsrs.Card(
            cardId: 0,
            state: fsrs.State.values[schedule.phase.index],
            step: schedule.step,
            stability: schedule.stability,
            difficulty: schedule.difficulty,
            due: schedule.due,
            lastReview: lastAt?.toUtc(),
          );
    final rating = switch (answer) {
      StudyAnswer.wrong => fsrs.Rating.again,
      StudyAnswer.almost => fsrs.Rating.hard,
      StudyAnswer.right => fsrs.Rating.good,
    };
    final next = scheduler.reviewCard(card, rating, reviewDateTime: at.toUtc()).card;
    return CardSchedule(
      due: next.due.toUtc(),
      phase: SchedulePhase.values[next.state.index],
      step: next.state == fsrs.State.review ? null : next.step,
      // Rounded as the file keeps them, so a record read back is the same.
      stability: next.stability == null ? null : _rounded(next.stability!),
      difficulty: next.difficulty == null ? null : _rounded(next.difficulty!),
    );
  }

  /// Four places are plenty, and keep the file short.
  static double _rounded(double n) => (n * 10000).roundToDouble() / 10000;

  /// How many new cards (never scheduled) a Due Today session takes at most.
  static const newPerSession = 20;

  /// The cards a Due Today session takes from [records] at [now]: the ones to review
  /// ([reviewCards]), then up to [newPerSession] new ones ([newCards]).
  static List<int> dueCards(List<CardRecord> records, DateTime now) => [
    ...reviewCards(records, now),
    ...newCards(records).take(newPerSession),
  ];

  /// The cards of [records] to review at [now]: those due before the day's end (local midnight),
  /// most overdue first, then those answered but never scheduled (an old record: due now).
  static List<int> reviewCards(List<CardRecord> records, DateTime now) {
    final end = dayEnd(now);
    final due = [
      for (final (i, r) in records.indexed)
        if (r.schedule case final s? when s.due.isBefore(end)) i,
    ]..sort((a, b) => records[a].schedule!.due.compareTo(records[b].schedule!.due));
    return [
      ...due,
      for (final (i, r) in records.indexed)
        if (r.schedule == null && !r.isFresh) i,
    ];
  }

  /// The cards of [records] never studied, in order.
  static List<int> newCards(List<CardRecord> records) => [
    for (final (i, r) in records.indexed)
      if (r.schedule == null && r.isFresh) i,
  ];

  /// The earliest time a card of [records] is due after today, if any is scheduled past it.
  static DateTime? nextDue(List<CardRecord> records, DateTime now) {
    final end = dayEnd(now);
    DateTime? next;
    for (final r in records) {
      final due = r.schedule?.due;
      if (due != null && !due.isBefore(end) && (next == null || due.isBefore(next))) next = due;
    }
    return next;
  }

  /// The end of [now]'s day where the device is: the next local midnight.
  static DateTime dayEnd(DateTime now) {
    final local = now.toLocal();
    return DateTime(local.year, local.month, local.day + 1);
  }
}

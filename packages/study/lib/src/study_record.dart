// What studying a deck of flashcards learns (FILE_FORMATS.md "A card's record"): each card's last
// answers and when it is due again, kept in the card's own record line in the deck's note
// ([CardRecord.toFields], internal 1381); [StudyRecords] reads the file they were kept in before.

import 'dart:math' as math;

import 'study_schedule.dart';

/// An answer to a card being studied (internal 1313): how much of it was missed.
enum StudyAnswer {
  wrong('w', 1),
  almost('a', 0.5),
  right('r', 0);

  const StudyAnswer(this.letter, this.miss);

  /// Its letter in the record.
  final String letter;

  /// How much it counts as missed: 1 Wrong, ½ Almost, 0 Right.
  final double miss;

  static StudyAnswer? ofLetter(String letter) => values.where((a) => a.letter == letter).firstOrNull;
}

/// How a card stands, from its record's [CardRecord.missScore].
enum CardStanding {
  /// Never answered.
  fresh,

  /// Mostly Wrong: a score of 0.6 or more.
  missed,

  /// Between: Almost, or Wrong and Right mixed.
  shaky,

  /// Mostly Right: under 0.3.
  known,
}

/// A card's record: its last answers, oldest first, when the last came, and when it is due again.
final class CardRecord {
  const CardRecord({this.answers = const [], this.at, this.schedule});

  /// The answers kept: the last [kept].
  final List<StudyAnswer> answers;
  final DateTime? at;

  /// When it is due again (spaced repetition); none before its first answer.
  final CardSchedule? schedule;

  static const kept = 12;

  /// Each answer counts [fading] times as much as the one after it.
  static const fading = 0.7;

  bool get isFresh => answers.isEmpty;

  /// This record with [answer] given at [at], the oldest answer dropped past [kept], its
  /// [schedule] moved on by [scheduler]: every answer counts, whatever the order studied in.
  CardRecord adding(StudyAnswer answer, DateTime at, {StudyScheduler scheduler = const StudyScheduler()}) {
    final all = [...answers, answer];
    return CardRecord(
      answers: all.sublist(math.max(0, all.length - kept)),
      at: at.toUtc(),
      schedule: scheduler.review(schedule, schedule == null ? null : this.at, answer, at),
    );
  }

  /// How much the card is missed, 0 (always Right) to 1 (always Wrong): the answers' [StudyAnswer.miss],
  /// the last counting most, each before it [fading] times as much, with one more answer of ½ at
  /// the weight of the last: a card never answered is ½, one Right answer ¼, one Wrong ¾.
  double get missScore {
    var sum = 0.5, weights = 1.0, weight = 1.0;
    for (final answer in answers.reversed) {
      sum += weight * answer.miss;
      weights += weight;
      weight *= fading;
    }
    return sum / weights;
  }

  CardStanding get standing => switch (missScore) {
    _ when isFresh => CardStanding.fresh,
    >= 0.6 => CardStanding.missed,
    >= 0.3 => CardStanding.shaky,
    _ => CardStanding.known,
  };

  int count(StudyAnswer answer) => answers.where((a) => a == answer).length;

  /// The fields a record line holds (FILE_FORMATS.md "A card's record"), in the order written.
  static const fieldNames = ['answers', 'at', 'due', 'phase', 'step', 'stability', 'difficulty'];

  /// Its record line's fields: none for a card never answered; times in UTC to the second.
  Map<String, String> toFields() {
    final schedule = this.schedule;
    if (isFresh && at == null && schedule == null) return const {};
    return {
      'answers': answers.map((a) => a.letter).join(),
      if (at case final at?) 'at': _time(at),
      if (schedule != null) ...{
        'due': _time(schedule.due),
        'phase': schedule.phase.name,
        if (schedule.step case final step?) 'step': '$step',
        if (schedule.stability case final n?) 'stability': _number(n),
        if (schedule.difficulty case final n?) 'difficulty': _number(n),
      },
    };
  }

  /// [fields] written in place of this record's in [fields]' line: the ones it doesn't know kept.
  Map<String, String> writtenOver(Map<String, String> fields) => {
    for (final MapEntry(:key, :value) in fields.entries)
      if (!fieldNames.contains(key)) key: value,
    ...toFields(),
  };

  /// Read back from a record line's [fields]; what doesn't read is none.
  factory CardRecord.fromFields(Map<String, String> fields) {
    final record = CardRecord.fromJson({'answers': fields['answers'] ?? '', 'at': fields['at']});
    return CardRecord(
      answers: record.answers,
      at: record.at,
      schedule: CardSchedule.fromJson({
        'due': fields['due'],
        'phase': fields['phase'],
        'step': int.tryParse(fields['step'] ?? ''),
        'stability': double.tryParse(fields['stability'] ?? ''),
        'difficulty': double.tryParse(fields['difficulty'] ?? ''),
      }),
    );
  }

  static String _time(DateTime time) {
    final t = time.toUtc();
    return DateTime.utc(
      t.year,
      t.month,
      t.day,
      t.hour,
      t.minute,
      t.second,
    ).toIso8601String().replaceFirst('.000Z', 'Z');
  }

  static String _number(double n) =>
      n == n.roundToDouble() ? n.toStringAsFixed(0) : '${(n * 10000).round() / 10000}';

  Map<String, Object?> toJson() => {
    'answers': answers.map((a) => a.letter).join(),
    if (at case final at?) 'at': at.toUtc().toIso8601String(),
    if (schedule case final schedule?) 'schedule': schedule.toJson(),
  };

  /// Read back from [json]; unknown letters are skipped, a bad time is none.
  factory CardRecord.fromJson(Object? json) {
    if (json is! Map) return const CardRecord();
    final letters = json['answers'];
    final answers = [
      if (letters is String)
        for (final letter in letters.split('')) ?StudyAnswer.ofLetter(letter),
    ];
    final at = switch (json['at']) {
      final String text => DateTime.tryParse(text)?.toUtc(),
      _ => null,
    };
    return CardRecord(
      answers: answers.sublist(math.max(0, answers.length - kept)),
      at: at,
      schedule: CardSchedule.fromJson(json['schedule']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CardRecord &&
      other.at == at &&
      other.schedule == schedule &&
      other.answers.length == answers.length &&
      Iterable<int>.generate(answers.length).every((i) => other.answers[i] == answers[i]);

  @override
  int get hashCode => Object.hash(at, schedule, Object.hashAll(answers));

  @override
  String toString() => 'CardRecord(${toJson()})';
}

/// Every deck's records as `.noteduo/flashcards.json` kept them before the cards did (internal 1381):
/// per deck (its note's path) per card (its front, trimmed). Read to move them into the notes.
final class StudyRecords {
  const StudyRecords([this.decks = const {}]);

  /// The metadata file's name (`.noteduo/<fileName>.json`).
  static const fileName = 'flashcards';

  final Map<String, Map<String, CardRecord>> decks;

  /// A card's key in its deck: its front, trimmed.
  static String cardKey(String front) => front.trim();

  CardRecord of(String deck, String front) => decks[deck]?[cardKey(front)] ?? const CardRecord();

  /// [front] of [deck] answered [answer] at [at].
  StudyRecords answered(
    String deck,
    String front,
    StudyAnswer answer,
    DateTime at, {
    StudyScheduler scheduler = const StudyScheduler(),
  }) => _withDeck(
    deck,
    (cards) => cards[cardKey(front)] = of(deck, front).adding(answer, at, scheduler: scheduler),
  );

  /// [front] of [deck] given [record] (a session's, after an answer).
  StudyRecords withRecord(String deck, String front, CardRecord record) =>
      _withDeck(deck, (cards) => cards[cardKey(front)] = record);

  /// [deck]'s records gone (Reset).
  StudyRecords withoutDeck(String deck) =>
      decks.containsKey(deck) ? StudyRecords({...decks}..remove(deck)) : this;

  /// A note or folder moved from [from] to [to] (vault paths): the decks it was or held follow,
  /// or null when none did.
  StudyRecords? following(String from, String to) {
    String? moved(String deck) => deck == from
        ? to
        : deck.startsWith('$from/')
        ? '$to${deck.substring(from.length)}'
        : null;
    if (!decks.keys.any((d) => moved(d) != null)) return null;
    return StudyRecords({for (final MapEntry(:key, :value) in decks.entries) moved(key) ?? key: value});
  }

  StudyRecords _withDeck(String deck, void Function(Map<String, CardRecord> cards) change) {
    final cards = {...?decks[deck]};
    change(cards);
    return StudyRecords({...decks, deck: cards});
  }

  /// Two devices' records (sync, FILE_FORMATS.md): each card the one answered last ([CardRecord.at];
  /// [ours] on a tie or without times), a deck or card on one side only kept.
  static StudyRecords merge(StudyRecords ours, StudyRecords theirs) {
    final decks = <String, Map<String, CardRecord>>{};
    for (final deck in {...ours.decks.keys, ...theirs.decks.keys}) {
      final mine = ours.decks[deck] ?? const {}, other = theirs.decks[deck] ?? const {};
      decks[deck] = {
        for (final card in {...mine.keys, ...other.keys})
          card: switch ((mine[card], other[card])) {
            (final a?, final b?) => (b.at != null && (a.at == null || b.at!.isAfter(a.at!))) ? b : a,
            (final a?, null) => a,
            (null, final b?) => b,
            (null, null) => const CardRecord(),
          },
      };
    }
    return StudyRecords(decks);
  }

  Map<String, Object?> toJson() => {
    'version': 1,
    'decks': {
      for (final MapEntry(key: deck, value: cards) in decks.entries)
        if (cards.isNotEmpty) deck: {for (final MapEntry(:key, :value) in cards.entries) key: value.toJson()},
    },
  };

  /// Read back from [json]; anything unreadable is none.
  factory StudyRecords.fromJson(Object? json) {
    final decks = json is Map ? json['decks'] : null;
    if (decks is! Map) return const StudyRecords();
    return StudyRecords({
      for (final MapEntry(:key, :value) in decks.entries)
        if (key is String && value is Map)
          key: {
            for (final MapEntry(key: card, value: record) in value.entries)
              if (card is String) card: CardRecord.fromJson(record),
          },
    });
  }
}

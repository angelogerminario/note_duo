import 'dart:math' as math;

import 'study_picker.dart';
import 'study_record.dart';
import 'study_schedule.dart';

/// The order cards are studied in (internal 1316–1317, 1323–1324, 1371). Every order goes until
/// each card is answered Almost or Right once.
enum StudyOrder {
  /// The deck's order.
  inOrder,

  /// Shuffled.
  shuffled,

  /// Missed cards first and more often ([WeakFirstPicker]).
  weakFirst,

  /// The cards due (spaced repetition, [StudyScheduler.dueCards]), in the order given.
  due,
}

/// Which side of a card is shown first.
enum StudySide { question, answer, mixed }

/// A session as it was before an answer ([StudySession.goBack]).
typedef _Before = ({
  int card,
  StudyAnswer answer,
  bool first,
  CardRecord record,
  Map<StudyAnswer, CardRecord> previews,
  List<int> queue,
  WeakFirstPicker? picker,
  bool backFirst,
});

/// Studying a few cards: the card in front, and what was answered. An Almost or Right card is done
/// for the round (internal 1371: its schedule brings an Almost one back sooner); in a queue (every
/// order but [StudyOrder.weakFirst]) a Wrong card comes back [wrongComesBack] cards later,
/// [StudyOrder.weakFirst] brings it back by its picker. Cards are their places in the records
/// given, which are kept up to date as answers come ([recordOf]). The last answer can be taken
/// back ([goBack]), the one that ended the round too.
final class StudySession {
  StudySession({
    required List<CardRecord> records,
    required this.order,
    this.side = StudySide.question,
    math.Random? random,
    this.scheduler = const StudyScheduler(),
  }) : assert(records.isNotEmpty),
       _records = [...records],
       _random = random ?? math.Random() {
    if (order == StudyOrder.weakFirst) {
      _picker = WeakFirstPicker(records.length, random: _random);
    } else {
      _queue.addAll(List.generate(records.length, (i) => i));
      if (order == StudyOrder.shuffled) _queue.shuffle(_random);
    }
    _advance();
  }

  final StudyOrder order;
  final StudySide side;

  /// Moves each card's schedule on as it is answered.
  final StudyScheduler scheduler;
  final List<CardRecord> _records;
  final math.Random _random;
  WeakFirstPicker? _picker;
  final _queue = <int>[];

  /// The cards answered at least once, and their first answer.
  final _first = <int, StudyAnswer>{};
  final _counts = {for (final a in StudyAnswer.values) a: 0};

  /// How many cards later a Wrong card comes back, once through.
  static const wrongComesBack = 3;

  int? _current;

  /// What each answer would make of the card in front's record ([preview]).
  final _previews = <StudyAnswer, CardRecord>{};
  _Before? _before;
  var _backFirst = false;
  var _step = 0;

  int get cardCount => _records.length;

  /// The card in front, or null once through.
  int? get current => _current;

  /// Whether the card in front shows its answer first.
  bool get backFirst => _backFirst;

  /// Counts the cards shown: a new one each answer.
  int get step => _step;

  bool get isDone => _current == null;

  /// Cards not yet done, the one in front among them.
  int get left => switch (_picker) {
    final picker? => picker.left,
    null => _queue.length + (_current == null ? 0 : 1),
  };

  /// How many answers were [answer].
  int count(StudyAnswer answer) => _counts[answer]!;

  int get answered => _counts.values.fold(0, (a, b) => a + b);

  /// How many cards were first answered [answer].
  int firstCount(StudyAnswer answer) => _first.values.where((a) => a == answer).length;

  /// The cards answered other than Right at least once, in the order first shown.
  List<int> get missed => [
    for (final MapEntry(:key, :value) in _first.entries)
      if (value != StudyAnswer.right) key,
  ];

  /// What [card] was first answered, or null.
  StudyAnswer? firstAnswer(int card) => _first[card];

  /// Every card, the weakest on top: by its first answer (one never answered last), then by its
  /// record, then in the round's order.
  List<int> get weakestFirst {
    double miss(int i) => _first[i]?.miss ?? -1;
    return List.generate(cardCount, (i) => i)..sort((a, b) {
      final byAnswer = miss(b).compareTo(miss(a));
      if (byAnswer != 0) return byAnswer;
      final byRecord = _records[b].missScore.compareTo(_records[a].missScore);
      return byRecord != 0 ? byRecord : a.compareTo(b);
    });
  }

  CardRecord recordOf(int card) => _records[card];

  /// The record of the card in front were it answered [answer] at [at] (when it is due again):
  /// the first preview of an answer is the one [answer] keeps, so the day a card is said to come
  /// back is the day it does, the scheduler's spread included.
  CardRecord preview(StudyAnswer answer, DateTime at) =>
      _previews[answer] ??= _records[_current!].adding(answer, at, scheduler: scheduler);

  /// The card in front answered [answer] at [at] (or when it was [preview]ed); the next comes to
  /// the front.
  void answer(StudyAnswer answer, DateTime at) {
    final card = _current;
    if (card == null) return;
    final after = preview(answer, at);
    _before = (
      card: card,
      answer: answer,
      first: !_first.containsKey(card),
      record: _records[card],
      previews: {..._previews},
      queue: [..._queue],
      picker: _picker == null ? null : WeakFirstPicker.of(_picker!),
      backFirst: _backFirst,
    );
    _records[card] = after;
    _counts[answer] = _counts[answer]! + 1;
    _first.putIfAbsent(card, () => answer);
    if (answer == StudyAnswer.wrong) {
      if (_picker == null) _queue.insert(math.min(wrongComesBack - 1, _queue.length), card);
    } else {
      _picker?.finish(card);
    }
    _advance();
  }

  /// Whether there is an answer to take back: the last one, once.
  bool get canGoBack => _before != null;

  /// Takes the last answer back: its card is in front again, its record and the cards to come as
  /// they were before it. Answered anew, its record goes on from there, as if the first answer had
  /// never been given (the same answer again keeps the same day).
  void goBack() {
    final before = _before;
    if (before == null) return;
    _before = null;
    _records[before.card] = before.record;
    _counts[before.answer] = _counts[before.answer]! - 1;
    if (before.first) _first.remove(before.card);
    _queue
      ..clear()
      ..addAll(before.queue);
    _picker = before.picker;
    _previews
      ..clear()
      ..addAll(before.previews);
    _backFirst = before.backFirst;
    _current = before.card;
    _step++;
  }

  void _advance() {
    _step++;
    _previews.clear();
    _current = switch (_picker) {
      final picker? => picker.next((i) => _records[i].missScore),
      null => _queue.isEmpty ? null : _queue.removeAt(0),
    };
    _backFirst = switch (side) {
      StudySide.question => false,
      StudySide.answer => true,
      StudySide.mixed => _random.nextBool(),
    };
  }
}

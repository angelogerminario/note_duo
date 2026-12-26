import 'dart:math' as math;

/// Picks the next card for "Weak first" (internal 1316, 1324): at random, a card's chance growing
/// with how much it is missed (its record's miss score, 0–1) but never under [floor], and with how
/// long it has waited. A card just shown waits for others ([cooldown]); one that has waited
/// [longestWait] times the deck's size is shown next. A card [finish]ed (answered Almost or Right)
/// leaves;
/// [next] is null once all have.
final class WeakFirstPicker {
  WeakFirstPicker(this.count, {math.Random? random})
    : assert(count > 0),
      _random = random ?? math.Random(),
      _waited = List.filled(count, 0);

  /// As [other] is now: a round gone back a card picks on from there.
  WeakFirstPicker.of(WeakFirstPicker other)
    : count = other.count,
      _random = other._random,
      _waited = [...other._waited] {
    _recent.addAll(other._recent);
    _done.addAll(other._done);
  }

  /// The number of cards, `0..count-1`.
  final int count;
  final math.Random _random;

  /// How many cards have been shown since each was.
  final List<int> _waited;

  /// The last cards shown, newest last.
  final _recent = <int>[];

  /// The cards finished: out of the round.
  final _done = <int>{};

  /// How many cards are still in the round.
  int get left => count - _done.length;

  /// [card] leaves the round.
  void finish(int card) => _done.add(card);

  /// The least a card's miss score counts as: a card always Right is still picked now and then.
  static const floor = 0.15;

  /// A card that has waited this many times [count] is shown next.
  static const longestWait = 2;

  /// How many of the last cards shown can't come next: 2 while 4 or more are [left], 1 while 2
  /// or 3 are.
  int get cooldown => left >= 4 ? 2 : math.max(0, math.min(1, left - 1));

  /// The next card, given each card's miss score now ([missScore] of its place); null once every
  /// card is finished.
  int? next(double Function(int card) missScore) {
    if (left == 0) return null;
    final blocked = _recent.length <= cooldown ? _recent : _recent.sublist(_recent.length - cooldown);
    final open = [
      for (var i = 0; i < count; i++)
        if (!_done.contains(i) && !blocked.contains(i)) i,
    ];
    final card = _overdue(open) ?? _weighted(open, missScore);
    _shown(card);
    return card;
  }

  /// The card waiting longest among [open], if it has waited too long.
  int? _overdue(List<int> open) {
    int? longest;
    for (final i in open) {
      if (_waited[i] >= longestWait * count && (longest == null || _waited[i] > _waited[longest])) {
        longest = i;
      }
    }
    return longest;
  }

  int _weighted(List<int> open, double Function(int) missScore) {
    final weights = [for (final i in open) weightOf(missScore(i), _waited[i], count)];
    final total = weights.fold(0.0, (a, b) => a + b);
    var roll = _random.nextDouble() * total;
    for (final (k, w) in weights.indexed) {
      roll -= w;
      if (roll < 0) return open[k];
    }
    return open.last;
  }

  /// A card's weight: its miss score (at least [floor]), times one more for every [count] cards it
  /// has waited.
  static double weightOf(double missScore, int waited, int count) =>
      math.max(floor, missScore.clamp(0.0, 1.0)) * (1 + waited / count);

  void _shown(int card) {
    for (var i = 0; i < count; i++) {
      _waited[i]++;
    }
    _waited[card] = 0;
    _recent.add(card);
    if (_recent.length > 2) _recent.removeAt(0);
  }
}

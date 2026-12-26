import 'package:flutter/widgets.dart';
import 'package:study/study.dart';

import '../design/design.dart';
import 'study_marks.dart';

/// What can be studied from a deck: what is due [today] (the ones about to be forgotten, then new
/// ones: Study's own pick), only the new ones ([fresh]), only those to [review], its [weak] cards
/// (missed or shaky), or [all] of them.
enum StudyKind { today, fresh, review, weak, all }

/// The places of [records] a [kind] studies at [now]: the due ones most overdue first, the new ones
/// in order (a day's worth), the weak ones weakest first, or all in the deck's order.
List<int> studyPicks(StudyKind kind, List<CardRecord> records, DateTime now) => switch (kind) {
  StudyKind.today => StudyScheduler.dueCards(records, now),
  StudyKind.fresh => [...StudyScheduler.newCards(records).take(StudyScheduler.newPerSession)],
  StudyKind.review => StudyScheduler.reviewCards(records, now),
  StudyKind.weak => [
    for (final (i, r) in records.indexed)
      if (r.standing case CardStanding.missed || CardStanding.shaky) i,
  ]..sort((a, b) => records[b].missScore.compareTo(records[a].missScore)),
  StudyKind.all => [for (var i = 0; i < records.length; i++) i],
};

/// The deck's panel at its top: four counts, always in the same place (New, To Review, Weak, All),
/// and one Study button that says what it takes. Left alone it picks by itself: what is due today,
/// the counts it takes lit; with nothing due the weak cards, or all of them, and a line says the
/// deck is caught up and when the next card is due. A tap on a count studies those instead, another
/// goes back to Study's own pick. Between them, once a card was answered, a bar of how the deck
/// stands. [onStudy] starts a round. Keys: `deck-today`, `deck-pick-<kind>`, `deck-number-<kind>`,
/// `deck-standing-bar`, `deck-caught-up`, `deck-study-button`.
class DeckToday extends StatefulWidget {
  const DeckToday({super.key, required this.records, required this.onStudy});

  /// The deck's cards' records, in its order.
  final List<CardRecord> records;
  final void Function(StudyKind kind) onStudy;

  @override
  State<DeckToday> createState() => _DeckTodayState();
}

class _DeckTodayState extends State<DeckToday> {
  /// The count tapped; null: Study picks by itself.
  StudyKind? _picked;

  static const _counts = [
    (StudyKind.fresh, 'New'),
    (StudyKind.review, 'To Review'),
    (StudyKind.weak, 'Weak'),
    (StudyKind.all, 'All'),
  ];

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final records = widget.records;
    final gap = context.tokens.gap;
    int count(StudyKind kind) => switch (kind) {
      StudyKind.fresh => StudyScheduler.newCards(records).length, // all of them, not a day's worth
      _ => studyPicks(kind, records, now).length,
    };
    final caughtUp = count(StudyKind.today) == 0;
    final kind = switch (_picked) {
      final picked? when count(picked) > 0 => picked,
      _ when !caughtUp => StudyKind.today,
      _ when count(StudyKind.weak) > 0 => StudyKind.weak,
      _ => StudyKind.all,
    };
    bool lit(StudyKind k) =>
        k == kind || kind == StudyKind.today && (k == StudyKind.fresh || k == StudyKind.review);
    final next = StudyScheduler.nextDue(records, now);
    return FCard(
      key: const Key('deck-today'),
      builder: (context, style, _) => Padding(
        padding: style.padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap * 1.5,
          children: [
            Row(
              spacing: gap,
              children: [
                for (final (k, label) in _counts)
                  Expanded(
                    child: _Count(
                      kind: k,
                      label: label,
                      count: count(k),
                      lit: count(k) > 0 && lit(k),
                      onPress: () => setState(() => _picked = _picked == k ? null : k),
                    ),
                  ),
              ],
            ),
            if (records.any((r) => !r.isFresh)) _Standing(records: records),
            if (caughtUp)
              Text(
                next == null ? 'No cards due' : 'Next card due ${dueWhen(next, now)}',
                key: const Key('deck-caught-up'),
                textAlign: TextAlign.center,
                style: context.text.mutedSm,
              ),
            FButton(
              key: const Key('deck-study-button'),
              prefix: const Icon(FLucideIcons.play),
              onPress: () => widget.onStudy(kind),
              child: Flexible(
                child: Text(
                  _study(kind, studyPicks(kind, records, now).length, count),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The button's words: "Study 6 New Cards", "Study 4 to Review", "Study 10 Cards" (both).
  String _study(StudyKind kind, int n, int Function(StudyKind) count) {
    final cards = n == 1 ? 'Card' : 'Cards';
    return switch (kind) {
      StudyKind.today when count(StudyKind.review) == 0 => 'Study $n New $cards',
      StudyKind.today when count(StudyKind.fresh) == 0 => 'Study $n to Review',
      StudyKind.today => 'Study $n $cards',
      StudyKind.fresh => 'Study $n New $cards',
      StudyKind.review => 'Study $n to Review',
      StudyKind.weak => 'Study $n Weak $cards',
      StudyKind.all => n == 1 ? 'Study 1 Card' : 'Study All $n Cards',
    };
  }
}

/// One of the four counts: its number over its name, tinted when Study takes it ([lit]); with none
/// it is pale and can't be tapped.
class _Count extends StatelessWidget {
  const _Count({
    required this.kind,
    required this.label,
    required this.count,
    required this.lit,
    required this.onPress,
  });

  final StudyKind kind;
  final String label;
  final int count;
  final bool lit;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors, gap = context.tokens.gap;
    final number = lit
        ? colors.primary
        : count == 0
        ? colors.mutedForeground
        : colors.foreground;
    return FTappable(
      key: Key('deck-pick-${kind.name}'),
      semanticsLabel: '$count $label',
      selected: lit,
      onPress: count == 0 ? null : onPress,
      builder: (context, variants, child) => AnimatedContainer(
        duration: context.motion(Motion.light),
        constraints: const BoxConstraints(minHeight: 44),
        padding: EdgeInsets.symmetric(vertical: gap, horizontal: gap / 2),
        decoration: BoxDecoration(
          color: lit
              ? Color.alphaBlend(colors.primary.withValues(alpha: 0.12), colors.card)
              : variants.contains(FTappableVariant.pressed) || variants.contains(FTappableVariant.hovered)
              ? colors.border
              : colors.muted,
          borderRadius: BorderRadius.all(context.tokens.corner(8)),
        ),
        child: child,
      ),
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$count',
              key: Key('deck-number-${kind.name}'),
              maxLines: 1,
              style: context.text.heading.copyWith(color: number),
            ),
            // Shrinks rather than break a word on a narrow phone.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, maxLines: 1, style: context.text.mutedXs),
            ),
          ],
        ),
      ),
    );
  }
}

/// How the deck's cards stand: a bar of known, shaky, missed and new in their colours, as wide
/// as their counts (each row of the list names its colour; a screen reader hears the counts).
class _Standing extends StatelessWidget {
  const _Standing({required this.records});

  final List<CardRecord> records;

  static const _order = [CardStanding.known, CardStanding.shaky, CardStanding.missed, CardStanding.fresh];

  @override
  Widget build(BuildContext context) {
    final counts = {for (final s in CardStanding.values) s: 0};
    for (final r in records) {
      counts[r.standing] = counts[r.standing]! + 1;
    }
    final s = context.tokens.scaling;
    final shown = [
      for (final st in _order)
        if (counts[st]! > 0) st,
    ];
    return Semantics(
      label: [for (final st in shown) '${counts[st]} ${st.label}'].join(', '),
      excludeSemantics: true,
      child: SizedBox(
        height: 6 * s,
        child: Row(
          key: const Key('deck-standing-bar'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 3 * s,
          children: [
            for (final st in shown)
              Expanded(
                flex: counts[st]!,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: st.color(context),
                    borderRadius: BorderRadius.all(context.tokens.capsule(6 * s)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

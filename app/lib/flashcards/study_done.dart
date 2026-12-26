import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';
import 'package:study/study.dart';

import '../design/design.dart';
import '../editor/editor.dart';
import 'study_buttons.dart';
import 'study_card.dart' show EdgeFade;
import 'study_marks.dart';

/// The end of a round: how many cards were right first time ("4 of 6 right"), what is left for
/// today or when the next is due, then every card of the round with how it was first answered,
/// the weakest on top. Under the list, always there: Practice the ones on top, those not right
/// ([onMissed]), and Back to the Deck ([onBack]). The list builds only the rows that show. Keys:
/// `study-done`, `study-score`, `study-next-due`, `study-result-<row>`, `study-missed`, `study-back`.
class StudyDone extends StatefulWidget {
  const StudyDone({
    super.key,
    required this.session,
    required this.cards,
    required this.dueLeft,
    required this.onMissed,
    required this.onBack,
  });

  final StudySession session;

  /// The round's cards, by the session's places.
  final List<Flashcard> cards;

  /// How many of the deck's cards are left to study today.
  final int dueLeft;
  final VoidCallback onMissed, onBack;

  @override
  State<StudyDone> createState() => _StudyDoneState();
}

class _StudyDoneState extends State<StudyDone> {
  late final _order = widget.session.weakestFirst;

  /// "Done for today. Next card due tomorrow.", "2 more cards are due today."
  String get _next {
    if (widget.dueLeft > 0) {
      return widget.dueLeft == 1
          ? '1 more card is due today.'
          : '${widget.dueLeft} more cards are due today.';
    }
    DateTime? next;
    for (final i in _order) {
      final due = widget.session.recordOf(i).schedule?.due;
      if (due != null && (next == null || due.isBefore(next))) next = due;
    }
    if (next == null) return 'Done for today.';
    return 'Done for today. Next card due ${dueWhen(next, DateTime.now())}.';
  }

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap, s = context.tokens.scaling;
    final session = widget.session;
    final missed = session.missed.length;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: StudyButtons.width * s),
        child: Column(
          key: const Key('study-done'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${session.firstCount(StudyAnswer.right)} of ${session.cardCount} right',
              key: const Key('study-score'),
              style: context.text.title,
            ),
            SizedBox(height: gap / 2),
            Text(_next, key: const Key('study-next-due'), style: context.text.mutedSm),
            SizedBox(height: gap * 2),
            Expanded(
              child: EdgeFade(
                child: ListView.builder(
                  padding: EdgeInsets.zero,
                  itemCount: _order.length,
                  itemBuilder: (context, row) => Padding(
                    padding: EdgeInsets.only(bottom: row == _order.length - 1 ? 0 : gap),
                    child: _Result(
                      key: Key('study-result-$row'),
                      front: widget.cards[_order[row]].front,
                      answer: session.firstAnswer(_order[row]),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(height: gap * 2),
            if (missed > 0) ...[
              FButton(
                key: const Key('study-missed'),
                prefix: const Icon(FLucideIcons.rotateCcw),
                onPress: widget.onMissed,
                child: Flexible(
                  child: Text(
                    missed == 1 ? 'Practice the One on Top' : 'Practice the $missed on Top',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              SizedBox(height: gap),
            ],
            FButton(
              key: const Key('study-back'),
              variant: missed > 0 ? .outline : .primary,
              onPress: widget.onBack,
              child: const Text('Back to the Deck'),
            ),
          ],
        ),
      ),
    );
  }
}

/// A card of the round: its question on one line and how it was first answered.
class _Result extends StatelessWidget {
  const _Result({super.key, required this.front, required this.answer});

  final String front;
  final StudyAnswer? answer;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    return FCard(
      builder: (context, style, _) => Padding(
        padding: EdgeInsets.symmetric(horizontal: gap * 1.75, vertical: gap * 1.5),
        child: Row(
          spacing: gap * 1.5,
          children: [
            Expanded(
              child: front.trim().isEmpty
                  ? Text('No question', style: context.text.mutedSm)
                  : DefaultTextStyle.merge(
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      child: NoteBlocksView(text: front, maxBlocks: 1),
                    ),
            ),
            if (answer case final answer?)
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: gap * 0.75,
                children: [
                  Icon(answer.icon, size: 16 * context.tokens.scaling, color: answer.color(context)),
                  Text(answer.label, style: context.text.sm.copyWith(color: answer.color(context))),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

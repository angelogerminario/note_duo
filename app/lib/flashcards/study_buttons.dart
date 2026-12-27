import 'package:flutter/widgets.dart';
import 'package:study/study.dart';

import '../design/design.dart';
import 'study_marks.dart';

/// The buttons under a card being studied: Show Answer (Show Question with [answerFirst]), then,
/// once [turned], Wrong, Almost and Right, each with when the card comes back ([when]). As tall for
/// one as for the other, so the card over them never changes. With [keys] each button carries its key.
/// Keys: `study-show`, `study-<answer>`, `study-when-<answer>`.
class StudyButtons extends StatelessWidget {
  const StudyButtons({
    super.key,
    required this.turned,
    required this.answerFirst,
    required this.keys,
    required this.when,
    required this.onTurn,
    required this.onAnswer,
  });

  final bool turned, answerFirst, keys;
  final String Function(StudyAnswer answer) when;
  final VoidCallback onTurn;
  final ValueChanged<StudyAnswer> onAnswer;

  /// The widest they and a card are (times the Size option's scale).
  static const width = 560.0;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap, s = context.tokens.scaling;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width * s),
        child: SizedBox(
          height: 58 * s,
          child: turned
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: gap,
                  children: [for (final a in StudyAnswer.values) Expanded(child: _answer(context, a))],
                )
              : Center(
                  child: FButton(
                    key: const Key('study-show'),
                    onPress: onTurn,
                    suffix: keys ? const KeyCap('Space') : null,
                    child: Flexible(child: Text(answerFirst ? 'Show Question' : 'Show Answer')),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _answer(BuildContext context, StudyAnswer answer) {
    final gap = context.tokens.gap;
    final color = answer.color(context);
    final colors = context.theme.colors;
    // The answer's colour, pale (internal 1954).
    ShapeDecoration box(double strength) => ShapeDecoration(
      shape: RoundedSuperellipseBorder(borderRadius: context.theme.style.borderRadius.md),
      color: Color.alphaBlend(color.withValues(alpha: strength), colors.card),
    );
    return FButton(
      key: Key('study-${answer.name}'),
      variant: .outline,
      style: .delta(
        decoration: .delta([
          .base(.value(box(0.12))),
          .match({.hovered, .pressed}, .value(box(0.2))),
        ]),
      ),
      onPress: () => onAnswer(answer),
      child: Flexible(
        // Shrinks to fit a narrow phone or large text rather than spill over.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: gap * 1.75,
            children: [
              if (keys) KeyCap('${answer.index + 1}'),
              Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 2,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: gap / 2,
                    children: [
                      Icon(answer.icon, color: color),
                      Text(answer.label, style: TextStyle(color: color)),
                    ],
                  ),
                  Text(when(answer), key: Key('study-when-${answer.name}'), style: context.text.mutedXs),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

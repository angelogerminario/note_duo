import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../design/design.dart';
import 'study_buttons.dart';

/// The room a round's cards have: the one in front ([card]) as large as the room lets it, with a
/// margin all round, and [behind] it the cards still to come, a sliver of each over its top: two at
/// most, then one, then none. The card's size is the room's alone: the same on both its sides and
/// however thin the pile is. In a tall window it stops at half as tall again as it is wide, an
/// index card still. Key: `study-pile-<n>` for each card behind.
class StudyPile extends StatelessWidget {
  const StudyPile({super.key, required this.behind, required this.card});

  final int behind;
  final Widget card;

  /// The cards that show behind the one in front, at most.
  static const most = 2;

  /// How much of each shows (times the Size option's scale).
  static const _sliver = 11.0;

  @override
  Widget build(BuildContext context) {
    final s = context.tokens.scaling;
    final sliver = _sliver * s;
    return LayoutBuilder(
      builder: (context, box) {
        final width = math.min(box.maxWidth, StudyButtons.width * s);
        final lift = math.min(sliver * most, box.maxHeight / 4);
        final height = math.min(box.maxHeight, width * 1.5 + lift);
        return Center(
          child: SizedBox(
            width: width,
            height: height,
            child: Stack(
              clipBehavior: Clip.none, // a card swiped away leaves its room
              children: [
                for (var i = most; i >= 1; i--)
                  Positioned(
                    key: ValueKey(i),
                    left: 12.0 * s * i,
                    right: 12.0 * s * i,
                    top: lift * (1 - i / most),
                    bottom: sliver,
                    child: AnimatedOpacity(
                      key: Key('study-pile-$i'),
                      opacity: i > behind ? 0 : const [0.75, 0.45][i - 1],
                      duration: context.motion(Motion.light),
                      child: const FCard(child: SizedBox.expand()),
                    ),
                  ),
                Positioned.fill(top: lift, child: card),
              ],
            ),
          ),
        );
      },
    );
  }
}

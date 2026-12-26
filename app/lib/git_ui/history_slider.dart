import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../design/design.dart';
import 'history_list.dart' show stepDetail, stepTitle;
import 'history_timeline.dart';
import 'version_note.dart' show amountWords;

/// A phone's way through a note's history, at the bottom of the page: the step on the page between
/// two arrows, and a mark for each step, the oldest first, taller where more changed. A drag or a tap
/// on the marks goes there; the words between the arrows show a session save by save, or as one.
class HistorySlider extends StatelessWidget {
  const HistorySlider({super.key, required this.timeline});

  final HistoryTimeline timeline;

  @override
  Widget build(BuildContext context) {
    final step = timeline.selected;
    if (step == null) return const SizedBox.shrink();
    final at = timeline.steps.indexOf(step);
    final session = step.session;
    final several = session != null && session.versions.length > 1;
    void move(int by) {
      if (timeline.move(by)) context.theme.hapticFeedback.selectionClick().ignore();
    }

    final caption = Column(
      children: [
        Text(
          stepTitle(context, timeline, step),
          textAlign: TextAlign.center,
          style: context.text.sm.semiBold,
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: context.tokens.gap / 2,
          children: [
            Flexible(
              child: Text(
                stepDetail(timeline, step),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.mutedXs,
              ),
            ),
            if (several)
              Icon(
                session == timeline.opened ? FLucideIcons.foldHorizontal : FLucideIcons.unfoldHorizontal,
                size: context.text.xs.fontSize,
                color: context.theme.colors.mutedForeground,
              ),
          ],
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            toolbarTip('Older Version', FButton.icon(
              key: const Key('history-older'),
              variant: .ghost,
              semanticsLabel: 'Older Version',
              onPress: at < timeline.steps.length - 1 ? () => move(1) : null,
              child: const Icon(FLucideIcons.chevronLeft),
            )),
            Expanded(
              child: several
                  ? FTappable(
                      key: Key('history-session-${session.latest.commit.id}'),
                      semanticsLabel: session == timeline.opened ? 'Show as one' : 'Show each save',
                      onPress: () => timeline.toggle(session),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 44),
                        child: Center(child: caption),
                      ),
                    )
                  : caption,
            ),
            toolbarTip('Newer Version', FButton.icon(
              key: const Key('history-newer'),
              variant: .ghost,
              semanticsLabel: 'Newer Version',
              onPress: at > 0 ? () => move(-1) : null,
              child: const Icon(FLucideIcons.chevronRight),
            )),
          ],
        ),
        _Marks(timeline: timeline, at: at),
      ],
    );
  }
}

class _Marks extends StatelessWidget {
  const _Marks({required this.timeline, required this.at});

  final HistoryTimeline timeline;

  /// The chosen step's place, newest first.
  final int at;

  @override
  Widget build(BuildContext context) {
    final steps = timeline.steps, n = steps.length;
    final colors = context.theme.colors;
    String say(int i) {
      final amount = timeline.amountOf(steps[i]);
      return [stepTitle(context, timeline, steps[i]), if (amount != null) amountWords(amount)].join(', ');
    }

    void go(int i) =>
        pickWithTap(context, steps[i] == timeline.selected ? null : () => timeline.select(steps[i]));
    return LayoutBuilder(
      builder: (context, room) {
        // The oldest at the left; a finger anywhere takes the mark nearest to it.
        void touch(double x) => go(n - 1 - (x / room.maxWidth * n).floor().clamp(0, n - 1));
        return Semantics(
          slider: true,
          label: 'Versions',
          value: say(at),
          increasedValue: at > 0 ? say(at - 1) : null,
          decreasedValue: at < n - 1 ? say(at + 1) : null,
          onIncrease: at > 0 ? () => go(at - 1) : null,
          onDecrease: at < n - 1 ? () => go(at + 1) : null,
          child: GestureDetector(
            key: const Key('history-marks'),
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => touch(d.localPosition.dx),
            onHorizontalDragStart: (d) => touch(d.localPosition.dx),
            onHorizontalDragUpdate: (d) => touch(d.localPosition.dx),
            child: CustomPaint(
              size: Size(room.maxWidth, 56 * context.tokens.scaling),
              painter: _MarksPainter(
                heights: [for (final step in steps.reversed) _height(timeline.amountOf(step))],
                at: n - 1 - at,
                mark: colors.mutedForeground.withValues(alpha: 0.5),
                chosen: colors.primary,
              ),
            ),
          ),
        );
      },
    );
  }

  /// 0 to 1, by the words that came and went: a scale on which one big paste leaves the small
  /// changes to be told apart.
  double _height(ChangeAmount? amount) {
    final most = timeline.mostWords;
    if (amount == null || most == 0) return 0;
    return math.log(1 + amount.added + amount.removed) / math.log(1 + most);
  }
}

class _MarksPainter extends CustomPainter {
  _MarksPainter({required this.heights, required this.at, required this.mark, required this.chosen});

  final List<double> heights;
  final int at;
  final Color mark, chosen;

  @override
  void paint(Canvas canvas, Size size) {
    final each = size.width / heights.length;
    for (final (i, h) in heights.indexed) {
      final picked = i == at;
      final width = picked ? 4.0 : math.min(3.0, math.max(1.0, each * 0.6));
      final height = picked ? size.height * (0.6 + 0.25 * h) : size.height * (0.14 + 0.5 * h);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset((i + 0.5) * each, size.height / 2), width: width, height: height),
          const Radius.circular(2),
        ),
        Paint()..color = picked ? chosen : mark,
      );
    }
  }

  @override
  bool shouldRepaint(_MarksPainter old) => true; // made again only when the timeline changes
}

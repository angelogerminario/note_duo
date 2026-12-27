import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';
import 'package:study/study.dart';

import '../design/design.dart';
import '../editor/editor.dart';
import 'study_marks.dart';

/// A card being studied (internal 1371): its section and how it went last time at its top, then
/// its question, large and bold. [turned], it flips over (internal 1383) to its answer side: the question
/// as bold in the top part, a line, and the answer under it (internal 1954), so both can be compared ([answerFirst]: the
/// other way round). It fills the room it is given (`StudyPile`), the same on both sides; a long
/// text scrolls inside it. A tap is [onTap] (turns it); once turned, a swipe answers ([onSwipe]): to
/// the right Right, to the left Wrong, the card leaving that way.
class StudyCard extends StatefulWidget {
  const StudyCard({
    super.key,
    required this.card,
    required this.record,
    required this.turned,
    required this.answerFirst,
    required this.onTap,
    required this.onSwipe,
  });

  final Flashcard card;

  /// Its record before this answer.
  final CardRecord record;
  final bool turned, answerFirst;
  final VoidCallback onTap;
  final ValueChanged<StudyAnswer> onSwipe;

  /// How long a card takes to flip over.
  static const flip = Motion.toolbar;

  @override
  State<StudyCard> createState() => _StudyCardState();
}

class _StudyCardState extends State<StudyCard> with TickerProviderStateMixin {
  /// How far the card is dragged sideways.
  late final _drag = AnimationController.unbounded(vsync: this);

  /// How far it has flipped: 0 its question's side up, 1 its answer's.
  late final _flip = AnimationController(vsync: this, duration: StudyCard.flip, value: widget.turned ? 1 : 0);
  late final _flipped = CurvedAnimation(parent: _flip, curve: Curves.easeInOutCubic);
  var _width = 1.0;

  /// How much larger the text is on a card with a lot of room, an iPad's (internal 1954).
  var _roomy = 1.0;
  var _gone = false;

  @override
  void didUpdateWidget(StudyCard old) {
    super.didUpdateWidget(old);
    if (old.turned == widget.turned) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _flip.value = widget.turned ? 1 : 0;
    } else if (widget.turned) {
      _flip.forward().ignore();
    } else {
      _flip.reverse().ignore();
    }
  }

  @override
  void dispose() {
    _flipped.dispose();
    _flip.dispose();
    _drag.dispose();
    super.dispose();
  }

  /// How far a card goes to be answered: a third of its width.
  double get _far => _width / 3;

  void _move(DragUpdateDetails details) {
    if (!widget.turned || _gone) return;
    _drag.value += details.delta.dx;
  }

  void _let(DragEndDetails details) {
    if (!widget.turned || _gone) return;
    final speed = details.velocity.pixelsPerSecond.dx;
    final far = _drag.value.abs() > _far || (speed.abs() > 900 && speed.sign == _drag.value.sign);
    if (!far || _drag.value == 0) {
      _drag.animateTo(0, duration: context.motion(Motion.move), curve: Motion.ease).ignore();
      return;
    }
    final right = _drag.value > 0;
    _gone = true;
    context.theme.hapticFeedback.selectionClick().ignore();
    _drag
        .animateTo((right ? 1.6 : -1.6) * _width, duration: context.motion(Motion.move), curve: Curves.easeIn)
        .whenComplete(() => widget.onSwipe(right ? StudyAnswer.right : StudyAnswer.wrong));
  }

  /// How large the question's text is, and its part of the answer side.
  static const _askedScale = 1.3, _askedPart = 0.4;

  /// A part of the answer side, [height] at least, its text clear of the line.
  Widget _part(double height, Widget child) => ConstrainedBox(
    constraints: BoxConstraints(minHeight: height),
    child: Padding(
      padding: EdgeInsets.symmetric(vertical: context.tokens.gap * 1.5),
      child: child,
    ),
  );

  /// What last time was: "New card", "Missed last time".
  ({String text, Color? color}) _last(BuildContext context) => switch (widget.record.answers.lastOrNull) {
    null => (text: 'New card', color: null),
    final a => (
      text: switch (a) {
        StudyAnswer.wrong => 'Missed last time',
        StudyAnswer.almost => 'Almost last time',
        StudyAnswer.right => 'Right last time',
      },
      color: a.color(context),
    ),
  };

  Widget _side(BuildContext context, String text, double scale, {required bool answer, bool bold = false}) =>
      text.trim().isEmpty
      ? Text(answer ? 'No answer' : 'No question', style: context.text.mutedSm)
      : MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(MediaQuery.textScalerOf(context).scale(1) * scale * _roomy),
          ),
          child: NoteBlocksView(text: text, weight: bold ? FontWeight.w700 : null, centered: true),
        );

  /// One side of the card: its top row, then the body [make] makes for the height left (scrolling
  /// when long).
  Widget _face(BuildContext context, Widget Function(double height) make) {
    final gap = context.tokens.gap;
    final card = widget.card;
    final last = _last(context);
    return FCard(
      builder: (context, style, _) => Padding(
        padding: style.padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap,
          children: [
            Row(
              spacing: gap,
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: card.section == null
                        ? null
                        : FBadge(
                            variant: .secondary,
                            child: Text(card.section!, maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                  ),
                ),
                Text(
                  last.text,
                  key: const Key('study-last'),
                  style: context.text.mutedXs.copyWith(color: last.color),
                ),
              ],
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => EdgeFade(
                  child: SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: box.maxHeight),
                      child: Center(child: make(box.maxHeight)),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final (asked, told) = widget.answerFirst ? (card.back, card.front) : (card.front, card.back);
    final turned = widget.turned;
    Widget front(BuildContext context) => _face(
      context,
      (_) => KeyedSubtree(
        key: const Key('study-asked'),
        child: _side(context, asked, _askedScale, answer: widget.answerFirst, bold: true),
      ),
    );
    Widget back(BuildContext context) => _face(
      context,
      (height) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _part(
            height * _askedPart,
            Center(
              key: const Key('study-asked'),
              child: _side(context, asked, _askedScale, answer: widget.answerFirst, bold: true),
            ),
          ),
          const Rule(),
          _part(
            height * (1 - _askedPart) - 2,
            Center(
              key: const Key('study-told'),
              child: _side(context, told, 1.2, answer: !widget.answerFirst),
            ),
          ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        _width = box.maxWidth;
        _roomy = box.biggest.shortestSide >= 560 * context.tokens.scaling ? 1.4 : 1;
        return SizedBox.expand(
          child: GestureDetector(
            onHorizontalDragUpdate: turned ? _move : null,
            onHorizontalDragEnd: turned ? _let : null,
            child: AnimatedBuilder(
              animation: _drag,
              builder: (context, child) {
                final dx = _drag.value;
                return Transform.translate(
                  offset: Offset(dx, 0),
                  child: Transform.rotate(
                    angle: dx / _width * 0.12,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        child!,
                        if (dx != 0) _Stamp(right: dx > 0, shown: (dx.abs() / _far).clamp(0.0, 1.0)),
                      ],
                    ),
                  ),
                );
              },
              child: FTappable(
                key: const Key('study-card'),
                semanticsLabel: turned
                    ? 'Card, answer shown. Tap to turn it back'
                    : 'Card. Tap to see the answer',
                onPress: widget.onTap,
                child: AnimatedBuilder(
                  animation: _flipped,
                  builder: (context, _) {
                    // Edge on half way: the other side comes up from there.
                    final t = _flipped.value;
                    final up = t >= 0.5;
                    return Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.0012)
                        ..rotateY((up ? t - 1 : t) * math.pi),
                      child: KeyedSubtree(key: ValueKey(up), child: up ? back(context) : front(context)),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The answer a card swiped will give: RIGHT or WRONG at its top corner, [shown] as far as it
/// has gone (0–1).
class _Stamp extends StatelessWidget {
  const _Stamp({required this.right, required this.shown});

  final bool right;
  final double shown;

  @override
  Widget build(BuildContext context) {
    final answer = right ? StudyAnswer.right : StudyAnswer.wrong;
    final color = answer.color(context);
    final pad = context.tokens.padding;
    return PositionedDirectional(
      top: pad,
      start: right ? pad : null,
      end: right ? null : pad,
      child: IgnorePointer(
        child: Opacity(
          opacity: shown,
          child: Transform.rotate(
            angle: right ? -0.2 : 0.2,
            child: Container(
              key: Key('study-stamp-${answer.name}'),
              padding: EdgeInsets.symmetric(horizontal: context.tokens.gap, vertical: context.tokens.gap / 2),
              decoration: BoxDecoration(
                border: Border.all(color: color, width: 2.5 * context.tokens.scaling),
                borderRadius: BorderRadius.all(context.tokens.corner(8)),
              ),
              child: Text(
                answer.label.toUpperCase(),
                style: context.text.heading.copyWith(color: color, letterSpacing: 1.5),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades out [child]'s top or bottom edge while there is more to scroll past it.
class EdgeFade extends StatefulWidget {
  const EdgeFade({super.key, required this.child});

  final Widget child;

  @override
  State<EdgeFade> createState() => _EdgeFadeState();
}

class _EdgeFadeState extends State<EdgeFade> {
  var _above = false, _below = false;

  bool _changed(ScrollMetricsNotification n) => _moved(n.metrics);

  bool _moved(ScrollMetrics metrics) {
    final above = metrics.extentBefore > 0.5, below = metrics.extentAfter > 0.5;
    if (above != _above || below != _below) {
      setState(() {
        _above = above;
        _below = below;
      });
    }
    return true; // the card's own scrolling: nobody else's business
  }

  @override
  Widget build(BuildContext context) {
    final fade = 28 * context.tokens.scaling;
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: _changed,
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) => _moved(n.metrics),
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) {
            final edge = bounds.height <= 0 ? 0.0 : (fade / bounds.height).clamp(0.0, 0.5);
            const shown = Color(0xFFFFFFFF), gone = Color(0x00FFFFFF);
            return LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [_above ? gone : shown, shown, shown, _below ? gone : shown],
              stops: [0, edge, 1 - edge, 1],
            ).createShader(bounds);
          },
          child: widget.child,
        ),
      ),
    );
  }
}

import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// [children] (themes' cards) in two rows, top to bottom, then sideways: all of them where they fit,
/// else a shelf that scrolls sideways with a part of the next card in view. One row where [beside] is
/// enough. The one at [shown] is scrolled into view when the shelf opens and when it changes.
class ThemeShelf extends StatefulWidget {
  const ThemeShelf({
    super.key,
    required this.beside,
    required this.width,
    required this.gap,
    required this.shown,
    required this.children,
  });

  /// How many cards stand beside each other in [width].
  final int beside;
  final double width, gap;
  final int shown;
  final List<Widget> children;

  @override
  State<ThemeShelf> createState() => _ThemeShelfState();
}

class _ThemeShelfState extends State<ThemeShelf> {
  late final _scroll = ScrollController(initialScrollOffset: _offsetOfShown(0));

  int get _rows => widget.children.length <= widget.beside ? 1 : 2;
  int get _columns => (widget.children.length / _rows).ceil();
  bool get _scrolls => _columns > widget.beside;

  /// A card's width: a third of the next one shows where there are more.
  double get _card => _scrolls
      ? (widget.width - widget.gap * widget.beside) / (widget.beside + 0.35)
      : (widget.width - widget.gap * (widget.beside - 1)) / widget.beside;

  /// Where the shelf stands with the card shown wholly in view, moved from [now] as little as it takes.
  double _offsetOfShown(double now) {
    if (!_scrolls || widget.shown < 0) return 0;
    final step = _card + widget.gap;
    final start = widget.shown ~/ _rows * step, end = _columns * step - widget.gap - widget.width;
    // A part of the card before it stays in view too.
    final most = start - (start > 0 ? _card * 0.35 + widget.gap : 0);
    final least = start + _card - widget.width + _card * 0.35 + widget.gap;
    return now.clamp(least < most ? least : most, most).clamp(0.0, end);
  }

  @override
  void didUpdateWidget(ThemeShelf old) {
    super.didUpdateWidget(old);
    if (old.shown == widget.shown && old.children.length == widget.children.length) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final to = _offsetOfShown(_scroll.offset), time = context.motion(Motion.move);
      if (to == _scroll.offset) return;
      if (time == Duration.zero) return _scroll.jumpTo(to);
      _scroll.animateTo(to, duration: time, curve: Motion.ease).ignore();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cards = widget.children, rows = _rows, gap = widget.gap;
    return SingleChildScrollView(
      key: const Key('theme-shelf'),
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      physics: _scrolls ? null : const NeverScrollableScrollPhysics(),
      // The ring round a card, and the shelf out to the screen's edges.
      clipBehavior: Clip.none,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: gap,
        children: [
          for (var column = 0; column < _columns; column++)
            SizedBox(
              width: _card,
              child: Column(
                spacing: gap,
                children: [
                  for (final card in cards.skip(column * rows).take(rows))
                    // Its own semantics node, as in a ReflowGrid.
                    Semantics(container: true, child: card),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

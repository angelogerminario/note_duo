import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// A board's surfaces: the lanes' ground, the cards' face and edge on it, the lane's edge.
typedef BoardColors = ({Color lane, Color laneEdge, Color card, Color cardEdge});

/// The colours of a board in [colors]' theme. In a light theme cards in the card's colour on lanes
/// in the muted one. In a dark theme the lighter of the two is the cards', so they stand on their
/// lane (most dark themes have a muted lighter than their card); a theme with one colour for both
/// gets cards a little lighter, one whose lanes are the page's colour an edge round them.
BoardColors boardColors(FColors colors) {
  if (colors.brightness == Brightness.light) {
    return (lane: colors.muted, laneEdge: colors.muted, card: colors.card, cardEdge: colors.border);
  }
  final lighterCard = _light(colors.card) > _light(colors.muted);
  final lane = lighterCard ? colors.muted : colors.card;
  var card = lighterCard ? colors.card : colors.muted;
  if (_light(card) - _light(lane) < _apart) {
    card = Color.alphaBlend(colors.foreground.withValues(alpha: 0.08), card);
  }
  final onPage = (_light(lane) - _light(colors.background)).abs() < _apart / 2;
  return (
    lane: lane,
    laneEdge: onPage ? colors.border : lane,
    card: card,
    cardEdge: Color.lerp(colors.border, colors.foreground, 0.1)!,
  );
}

/// Less than this between two greys (of 1) can't be told apart.
const _apart = 0.02;

double _light(Color c) => HSLColor.fromColor(c).lightness;

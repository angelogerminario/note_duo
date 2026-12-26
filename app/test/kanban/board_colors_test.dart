// A board's colours in any theme: the cards stand on their lane.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/kanban/board_colors.dart';

double _light(Color c) => HSLColor.fromColor(c).lightness;

void main() {
  final dark = FColors.neutralDark, light = FColors.neutralLight;

  test('in a dark theme the cards are the lighter of the two greys, whichever that is', () {
    for (final (card, muted) in [
      (const Color(0xff171717), const Color(0xff262626)),
      (const Color(0xff303040), const Color(0xff202028)),
    ]) {
      final c = boardColors(dark.copyWith(card: card, muted: muted));
      expect({c.card, c.lane}, {card, muted});
      expect(_light(c.card), greaterThan(_light(c.lane)));
    }
  });

  test('one grey for both, or lanes in the page’s colour: still told apart', () {
    const grey = Color(0xff202020);
    final same = boardColors(dark.copyWith(card: grey, muted: grey));
    expect(_light(same.card), greaterThan(_light(same.lane)));
    final page = boardColors(dark.copyWith(background: grey, card: grey, muted: const Color(0xff303030)));
    expect(page.laneEdge, isNot(page.lane));
  });

  test('a light theme keeps its cards’ colour on the muted lanes', () {
    final FColors(:card, :muted) = light;
    final c = boardColors(light);
    expect((c.card, c.lane), (card, muted));
  });
}

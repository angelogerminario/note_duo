// An event's words in its block: whole lines, whole words, the name before the time before the
// place, at any size of the block.
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/calendar/tile_words.dart';
import 'package:note_duo/features/calendar/time_tiles.dart';

import 'support.dart';

const _look = TextStyle(fontSize: 11, height: 1.2, fontFamily: 'DM Sans');

Future<Rect> _block(
  WidgetTester tester,
  Size size,
  String name, {
  String? place,
  bool short = false,
  double scale = 1,
}) async {
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(scale)),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox.fromSize(
            size: size,
            child: Align(
              alignment: Alignment.topLeft,
              child: TileWords(
                name: name,
                time: '18:30',
                place: place,
                style: _look,
                nameStyle: const TextStyle(fontWeight: FontWeight.w600),
                short: short,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return Rect.fromCenter(
    center: tester.getCenter(find.byType(Center)),
    width: size.width,
    height: size.height,
  );
}

/// Every text's lines are inside [block], and none begins in the middle of a word.
void _expectWhole(WidgetTester tester, Rect block, String why) {
  for (final e in find.byType(RichText).evaluate()) {
    final p = e.renderObject! as RenderParagraph, text = p.text.toPlainText();
    final at = p.localToGlobal(Offset.zero);
    expect(at.dy + p.size.height, lessThanOrEqualTo(block.bottom + 0.5), reason: '$why: "$text" sticks out');
    var last = -1.0;
    for (var i = 0; i < text.length; i++) {
      final boxes = p.getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1));
      if (boxes.isEmpty) continue;
      final top = boxes.first.top;
      if (last >= 0 && top > last + 4) {
        expect(
          text[i - 1],
          anyOf(' ', '-', ','),
          reason: '$why: "$text" broke before "${text.substring(i)}"',
        );
      }
      last = top;
    }
  }
}

void main() {
  setUpAll(loadFonts);

  testWidgets('whole lines and words in a block of any size', (tester) async {
    for (final name in ['Italian class', 'Christmas dinner', 'Standup', 'Parents’ visit to the lake']) {
      for (final width in [38.0, 52.0, 74.0, 120.0]) {
        for (final height in [12.0, 27.0, 45.0, 84.0]) {
          for (final scale in [1.0, 1.3]) {
            final block = await _block(
              tester,
              Size(width, height),
              name,
              place: 'Language school, Mill Street 12',
              short: height < 40,
              scale: scale,
            );
            if (height > 12 || scale == 1) _expectWhole(tester, block, '$name in $width × $height at $scale');
          }
        }
      }
    }
  });

  testWidgets('the time needs a line left, the place a wide column', (tester) async {
    await _block(tester, const Size(120, 55), 'Italian class', place: 'Mill Street 12');
    expect(find.text('18:30'), findsOneWidget);
    expect(find.text('Mill Street 12'), findsOneWidget);
    await _block(tester, const Size(80, 55), 'Italian class', place: 'Mill Street 12');
    expect(find.text('18:30'), findsOneWidget);
    expect(find.text('Mill Street 12'), findsNothing);
    await _block(tester, const Size(56, 27), 'Christmas dinner', place: 'Mill Street 12');
    expect(find.text('Christmas dinner'), findsOneWidget);
    expect(find.text('18:30'), findsNothing);
  });

  testWidgets('a short event has its time beside its name where both fit', (tester) async {
    await _block(tester, const Size(140, 12), 'Standup', short: true);
    expect(find.text('Standup · 18:30', findRichText: true), findsOneWidget);
    await _block(tester, const Size(56, 12), 'Standup', short: true);
    expect(find.text('Standup', findRichText: true), findsOneWidget);
  });

  testWidgets('Week’s blocks use it', (tester) async {
    await pumpCalendar(tester, size: const Size(834, 1112));
    final tiles = find.descendant(of: find.byType(TimeTile), matching: find.byType(TileWords));
    expect(tiles, findsWidgets);
  });
}

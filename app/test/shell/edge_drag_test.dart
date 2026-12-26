// The compact shell's edge strips (internal 994): a strip takes a sideways drag only its way, so
// a drag the other way from inside it still goes to the page (a tab strip or a table scrolling).
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/shell/sidebar_reveal.dart';

/// A page taking sideways drags under a 50 px strip at the left edge that takes rightward ones.
Future<(List<String>, List<String>)> _pumpStrip(WidgetTester tester) async {
  final page = <String>[], strip = <String>[];
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (_) => page.add('start'),
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 50,
            child: RawGestureDetector(
              behavior: HitTestBehavior.translucent,
              gestures: {
                EdgeDragRecognizer: GestureRecognizerFactoryWithHandlers<EdgeDragRecognizer>(
                  EdgeDragRecognizer.new,
                  (drag) => drag
                    ..sign = 1
                    ..onStart = ((_) => strip.add('start'))
                    ..onEnd = ((_) => strip.add('end')),
                ),
              },
            ),
          ),
        ],
      ),
    ),
  );
  return (page, strip);
}

void main() {
  testWidgets('a drag its way from anywhere in the strip is the strip\'s', (tester) async {
    final (page, strip) = await _pumpStrip(tester);
    await tester.timedDragFrom(
      const Offset(40, 300),
      const Offset(200, 0),
      const Duration(milliseconds: 400),
    );
    expect(strip, ['start', 'end']);
    expect(page, isEmpty);
  });

  testWidgets("a drag the other way from inside the strip is the page's", (tester) async {
    final (page, strip) = await _pumpStrip(tester);
    await tester.timedDragFrom(
      const Offset(40, 300),
      const Offset(-30, 0),
      const Duration(milliseconds: 300),
    );
    expect(page, ['start']);
    expect(strip, isEmpty);
  });

  testWidgets('a still press starts nothing', (tester) async {
    final (page, strip) = await _pumpStrip(tester);
    await tester.tapAt(const Offset(20, 300));
    await tester.pump();
    expect(strip, isEmpty);
  });
}

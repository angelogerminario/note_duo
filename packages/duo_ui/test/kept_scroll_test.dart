// A kept scroll (internal 1039): its offset comes back when it is built again in the same
// route; the scroll views inside it (forui's tile groups and menus) keep nothing of it, so
// none starts past its end and springs back from its top.
import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _outer = Key('outer');

/// A kept page of [boxes] boxes, each a scroll view of its own (a tile group), shown while
/// [shown].
Widget _page({required bool shown, int boxes = 12}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(size: Size(400, 600)),
    child: PageStorage(
      bucket: _bucket,
      child: shown
          ? KeptScroll(
              id: 'page',
              builder: (context, controller) => SingleChildScrollView(
                key: _outer,
                controller: controller,
                child: Column(
                  children: [
                    for (var i = 0; i < boxes; i++)
                      SizedBox(
                        key: Key('box-$i'),
                        height: 100,
                        child: const SingleChildScrollView(child: SizedBox(height: 60)),
                      ),
                  ],
                ),
              ),
            )
          : const SizedBox(),
    ),
  ),
);

final _bucket = PageStorageBucket();

/// The boxes' own scroll positions.
List<ScrollPosition> _inner(WidgetTester tester) => [
  for (final state in tester.stateList<ScrollableState>(
    find.descendant(
      of: find.byWidgetPredicate((w) => '${w.key}'.contains("'box-")),
      matching: find.byType(Scrollable),
    ),
  ))
    if (state.position.hasContentDimensions) state.position,
];

double _offset(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;

void main() {
  testWidgets('built again, the page is where it was and the boxes in it at their top', (tester) async {
    await tester.pumpWidget(_page(shown: true));
    await tester.drag(find.byKey(_outer), const Offset(0, -500));
    await tester.pumpAndSettle();
    final scrolled = _offset(tester);
    expect(scrolled, greaterThan(300));

    await tester.pumpWidget(_page(shown: false)); // the page left
    await tester.pumpWidget(_page(shown: true)); // and back
    expect(_offset(tester), scrolled, reason: 'its place kept');
    final boxes = _inner(tester);
    expect(boxes, isNotEmpty);
    for (final box in boxes) {
      expect(box.pixels, 0, reason: 'from the first frame: none restored the page’s offset');
    }
  });

  testWidgets('a box made after the page scrolled (a menu opening) starts at its top', (tester) async {
    await tester.pumpWidget(_page(shown: true, boxes: 8));
    await tester.drag(find.byKey(_outer), const Offset(0, -100));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_page(shown: true));
    await tester.pump();
    expect(_inner(tester).map((p) => p.pixels).toSet(), {0.0});
  });
}

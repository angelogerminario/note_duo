import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('a row let go, dragged or thrown, stops on an item ($platform)', (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: ListView.builder(
            controller: scroll,
            scrollDirection: Axis.horizontal,
            physics: StepScrollPhysics(
              50,
              parent: platform == TargetPlatform.iOS
                  ? const BouncingScrollPhysics()
                  : const ClampingScrollPhysics(),
            ),
            itemExtent: 50,
            itemCount: 200,
            itemBuilder: (_, i) => Text('$i'),
          ),
        ),
      );
      final row = find.byType(ListView);
      void onAnItem() => expect(scroll.offset % 50, anyOf(closeTo(0, 0.6), closeTo(50, 0.6)));

      await tester.drag(row, const Offset(-130, 0));
      await tester.pumpAndSettle();
      onAnItem();
      expect(scroll.offset, greaterThan(50));
      final before = scroll.offset;
      await tester.fling(row, const Offset(-120, 0), 2500);
      await tester.pumpAndSettle();
      onAnItem();
      expect(scroll.offset, greaterThan(before + 200), reason: 'a throw goes on');
      await tester.fling(row, const Offset(300, 0), 9000);
      await tester.pumpAndSettle();
      onAnItem();
      scroll.jumpTo(0);
      await tester.drag(row, const Offset(90, 0));
      await tester.pumpAndSettle();
      expect(scroll.offset, closeTo(0, 0.6), reason: 'back from past the end');
    });
  }
}

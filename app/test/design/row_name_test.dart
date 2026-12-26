// A sidebar row's name cut with "…": the letters keep their feet (g, p, y), the row its height.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';

void main() {
  testWidgets('its line is taller than the letters, its place as tall as they are', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: DefaultTextStyle(
            style: TextStyle(fontSize: 14, height: 1),
            child: SizedBox(width: 60, child: RowName('Typography and pages')),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(RowName)), const Size(60, 14));
    final text = tester.renderObject<RenderParagraph>(find.byType(RichText));
    expect(text.didExceedMaxLines, isTrue);
    expect(text.size.height, greaterThanOrEqualTo(14 * 1.3));
    expect(
      tester.getCenter(find.byType(RichText)).dy,
      moreOrLessEquals(tester.getCenter(find.byType(RowName)).dy, epsilon: 0.5),
    );
  });
}

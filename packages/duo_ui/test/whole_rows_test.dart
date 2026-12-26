// A list in a box ends on a whole row, whatever is in it.
import 'package:duo_ui/src/whole_rows.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the list ends where the last row that fits does', () {
    final rows = [for (var i = 0; i < 10; i++) (i * 30.0, i * 30.0 + 30)];
    expect(wholeRowsEnd(rows, 100), 90);
    expect(wholeRowsEnd(rows, 90), 90);
    expect(wholeRowsEnd(rows, 400), 400, reason: 'all fit');
    expect(wholeRowsEnd(rows, 20), 20, reason: 'none fits');
    expect(wholeRowsEnd(const [], 50), 50);
    // Two columns whose rows aren't level: no row of either is cut.
    expect(wholeRowsEnd([(0, 30), (30, 60), (60, 90), (0, 45), (45, 60), (60, 105)], 100), 60);
  });

  testWidgets('a box over rows cuts none, and follows other rows', (tester) async {
    Future<double> endWith(double row) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 200,
              height: 100,
              child: WholeRows(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (var i = 0; i < 20; i++) WholeRow(child: SizedBox(height: row, width: 50)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      return tester.getRect(find.byType(SingleChildScrollView)).bottom;
    }

    expect(await endWith(30), 90);
    expect(await endWith(40), 80);
    expect(tester.getSize(find.byType(WholeRows)), const Size(200, 100), reason: 'the box stays');
  });
}

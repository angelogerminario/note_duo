// The phone's top band: one height under the status bar (internal 1840); beside the
// folded Duo's camera its row, in the room iOS gives a top bar there (internal 1273).
import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

double? _height;
bool? _inRow;
double? _middle;
EdgeInsets? _padding;

Widget _band(
  EdgeInsets padding, {
  Size size = const Size(400, 850),
  CameraCorner corner = CameraCorner.none,
  Rect? bar,
}) => MediaQuery(
  data: MediaQueryData(size: size, padding: padding, viewPadding: padding),
  child: TopBand(
    corner: corner,
    bar: bar,
    child: Builder(
      builder: (context) {
        _height = TopBand.heightOf(context);
        _inRow = TopBand.inRowOf(context);
        _middle = TopBand.middleOf(context);
        _padding = TopBand.paddingOf(context);
        return const SizedBox();
      },
    ),
  ),
);

void main() {
  testWidgets('one height, under the status bar or without one', (tester) async {
    await tester.pumpWidget(_band(const EdgeInsets.only(top: 82)));
    expect(_height, TopBand.height);
    // A note: the status bar in the column on the right, no top inset.
    await tester.pumpWidget(_band(const EdgeInsets.only(right: 84)));
    expect(_height, TopBand.height);
    await tester.pumpWidget(_band(EdgeInsets.zero));
    expect(_height, TopBand.height);
  });

  test('icons grow with the button, between 22 and 28', () {
    expect(TopBand.iconFor(44), 22);
    expect(TopBand.iconFor(58), 28);
    expect(TopBand.iconFor(60), 28);
  });

  group('the camera in a corner', () {
    const duo = Size(461, 1000);
    // What iOS gives a 44-point top bar there: 84 of the corner are the camera's.
    const bar = Rect.fromLTRB(2, 26, 377, 70);

    testWidgets('the band is its row: beside it, on its line', (tester) async {
      await tester.pumpWidget(
        _band(const EdgeInsets.only(top: 82), size: duo, corner: CameraCorner.right, bar: bar),
      );
      expect(_inRow, isTrue);
      expect(_middle, bar.center.dy, reason: 'the camera\'s line');
      expect(_height, bar.bottom + TopBand.margin, reason: 'from the screen\'s top, the bar and its margin');
      expect(_padding!.right, 84);
      expect(_padding!.left, 0, reason: 'the bar\'s hair at the other end is the rows\' own margin');
      // A note: its tools up the camera's edge, no row to share, its buttons on the same line.
      await tester.pumpWidget(
        _band(const EdgeInsets.only(right: 84), size: duo, corner: CameraCorner.right, bar: bar),
      );
      expect(_inRow, isFalse);
      expect(_middle, bar.center.dy);
      expect(_padding!.right, 84);
    });

    testWidgets('a Live Activity round it narrows the row', (tester) async {
      await tester.pumpWidget(
        _band(
          const EdgeInsets.only(top: 82),
          size: duo,
          corner: CameraCorner.right,
          bar: const Rect.fromLTRB(2, 26, 300, 70),
        ),
      );
      expect(_padding!.right, 161);
    });

    testWidgets('a pushed page\'s header: ‹ and the title in its row, short of it', (tester) async {
      Future<(Rect, Rect)> header(CameraCorner corner) async {
        tester.view
          ..physicalSize = duo
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: FBasicTheme(
              data: appTheme(const ThemeOptions(), Brightness.light, TargetPlatform.iOS),
              child: MediaQuery(
                data: const MediaQueryData(size: duo, padding: EdgeInsets.only(top: 82)),
                child: TopBand(
                  corner: corner,
                  bar: corner == CameraCorner.none ? null : bar,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: BandHeader(title: 'Settings', backKey: const Key('back'), onBack: () {}),
                  ),
                ),
              ),
            ),
          ),
        );
        return (tester.getRect(find.byKey(const Key('back'))), tester.getRect(find.text('Settings')));
      }

      final (back, title) = await header(CameraCorner.right);
      expect(back.center.dy, moreOrLessEquals(bar.center.dy, epsilon: 1));
      expect(title.center.dy, moreOrLessEquals(bar.center.dy, epsilon: 1));
      expect(title.left, inInclusiveRange(back.right, back.right + 24), reason: 'beside ‹');
      expect(title.right, lessThan(bar.right));
      expect(
        tester.getRect(find.byType(BandHeader)).bottom,
        lessThan(82 + back.height),
        reason: 'no empty row over it',
      );

      final (below, middle) = await header(CameraCorner.none);
      expect(below.top, greaterThanOrEqualTo(82), reason: 'under the status bar');
      expect(middle.center.dx, moreOrLessEquals(duo.width / 2, epsilon: 1));
    });
  });

  testWidgets('no corner (an island in the middle): under the row as before', (tester) async {
    await tester.pumpWidget(_band(const EdgeInsets.only(top: 62)));
    expect(_inRow, isFalse);
    expect(_padding, const EdgeInsets.only(top: 62));
    expect(_middle, 62 + TopBand.height / 2);
  });
}

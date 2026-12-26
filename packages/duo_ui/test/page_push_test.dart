// A phone's push and pop (internal 1093): both pages in the tree while they move, the one
// opened over the one left, the one left keeping its state; back, the one on top slides away.
import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A page that counts its states: the one leaving must keep its own.
class _Page extends StatefulWidget {
  const _Page(this.name);
  final String name;

  @override
  State<_Page> createState() => _PageState();
}

int _made = 0;

class _PageState extends State<_Page> {
  @override
  void initState() {
    super.initState();
    _made++;
  }

  @override
  Widget build(BuildContext context) => SizedBox.expand(child: Center(child: Text(widget.name)));
}

Widget _push(String id, PageMove move, {bool reduceMotion = false}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(size: const Size(400, 800), disableAnimations: reduceMotion),
    child: PagePush(id: id, move: move, color: const Color(0xFFFFFFFF), child: _Page(id)),
  ),
);

double _left(WidgetTester tester, String name) => tester.getTopLeft(find.text(name)).dx;

void main() {
  setUp(() => _made = 0);

  testWidgets('a page opened slides in from the right over the one left, which drifts left', (tester) async {
    await tester.pumpWidget(_push('A', PageMove.none));
    final restA = _left(tester, 'A');
    await tester.pumpWidget(_push('B', PageMove.push));
    await tester.pump(PagePush.duration * 0.3);
    expect(find.text('A'), findsOneWidget, reason: 'the page left stays while it moves');
    expect(_left(tester, 'B'), greaterThan(restA), reason: 'B on its way in from the right');
    expect(_left(tester, 'A'), lessThan(restA), reason: 'A drifting left under it');
    expect(_made, 2, reason: 'A kept its state');
    // B is over A: a tap at the middle reaches B's text, not A's.
    await tester.pumpAndSettle();
    expect(find.text('A'), findsNothing);
    expect(_left(tester, 'B'), moreOrLessEquals(restA));
  });

  testWidgets('back: the page on top slides out to the right, the one under comes from the left', (
    tester,
  ) async {
    await tester.pumpWidget(_push('B', PageMove.none));
    final rest = _left(tester, 'B');
    await tester.pumpWidget(_push('A', PageMove.pop));
    await tester.pump(PagePush.duration * 0.3);
    expect(_left(tester, 'B'), greaterThan(rest), reason: 'B leaving to the right');
    expect(_left(tester, 'A'), lessThan(rest), reason: 'A coming back from the left');
    final stack = tester.widget<Stack>(
      find.descendant(of: find.byType(PagePush), matching: find.byType(Stack)).first,
    );
    expect((stack.children.last.key! as ValueKey).value, 'B', reason: 'the page leaving is on top');
    await tester.pumpAndSettle();
    expect(find.text('B'), findsNothing);
  });

  testWidgets('a page come back to before the motion ends is the same one', (tester) async {
    await tester.pumpWidget(_push('A', PageMove.none));
    await tester.pumpWidget(_push('B', PageMove.push));
    await tester.pump(PagePush.duration * 0.2);
    await tester.pumpWidget(_push('A', PageMove.pop));
    await tester.pumpAndSettle();
    expect(_made, 2, reason: 'A was never made again');
    expect(find.text('A'), findsOneWidget);
  });

  testWidgets('Reduce Motion: the page changes at once', (tester) async {
    await tester.pumpWidget(_push('A', PageMove.none, reduceMotion: true));
    await tester.pumpWidget(_push('B', PageMove.push, reduceMotion: true));
    await tester.pump();
    expect(find.text('A'), findsNothing);
    expect(find.text('B'), findsOneWidget);
  });

  testWidgets("a swipe tried first takes the finger while it starts; else the page's own", (tester) async {
    final inner = PageSwipe();
    var innerShown = true;
    final outer = PageSwipe(first: () => innerShown ? inner : null);
    var backs = <String>[];
    Widget frame() => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(400, 800)),
        child: PagePush(
          id: 'page',
          move: PageMove.none,
          color: const Color(0xFFFFFFFF),
          swipe: outer,
          under: () => (id: 'home', child: const _Page('home')),
          onSwiped: () => backs.add('page'),
          child: PagePush(
            id: 'study',
            move: PageMove.none,
            color: const Color(0xFFFFFFFF),
            swipe: inner,
            under: () => innerShown ? (id: 'deck', child: const _Page('deck')) : null,
            onSwiped: () => backs.add('study'),
            child: const _Page('study'),
          ),
        ),
      ),
    );
    await tester.pumpWidget(frame());
    expect(outer.start(), isTrue);
    outer.update(150);
    await tester.pump();
    expect(find.text('deck'), findsOneWidget, reason: "the page's own page shows under the finger");
    expect(find.text('home'), findsNothing);
    outer.end(1000);
    await tester.pumpAndSettle();
    expect(backs, ['study']);

    innerShown = false;
    backs = [];
    await tester.pumpWidget(frame());
    await tester.pumpAndSettle();
    expect(outer.start(), isTrue);
    outer.update(150);
    await tester.pump();
    expect(find.text('home'), findsOneWidget, reason: "nothing to go back to inside: the frame's swipe");
    outer.cancel();
    await tester.pumpAndSettle();
    expect(backs, isEmpty);
  });
}

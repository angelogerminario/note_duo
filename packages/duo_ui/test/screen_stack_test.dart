// ScreenStack (the app's screens, internal 927): each screen is made once and kept from then
// on; only the one on show is on stage, from the first frame, and ticks or takes the focus.
import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Counted extends StatefulWidget {
  const _Counted(this.label);

  final String label;
  static final made = <String>[];

  @override
  State<_Counted> createState() => _CountedState();
}

class _CountedState extends State<_Counted> {
  @override
  void initState() {
    super.initState();
    _Counted.made.add(widget.label);
  }

  @override
  Widget build(BuildContext context) => Text(widget.label, textDirection: TextDirection.ltr);
}

Widget _stack(String current) => Directionality(
  textDirection: TextDirection.ltr,
  child: ScreenStack<String>(current: current, builder: (_, s) => _Counted(s)),
);

void main() {
  setUp(_Counted.made.clear);

  testWidgets('each screen is made once; going back finds the same one', (tester) async {
    await tester.pumpWidget(_stack('notes'));
    await tester.pumpWidget(_stack('todo'));
    expect(find.text('todo').hitTestable(), findsOneWidget, reason: 'there at once');
    await tester.pumpAndSettle();
    expect(find.text('notes'), findsNothing);
    expect(find.text('notes', skipOffstage: false), findsOneWidget);
    await tester.pumpWidget(_stack('calendar'));
    await tester.pumpWidget(_stack('notes'));
    await tester.pumpWidget(_stack('todo'));
    expect(_Counted.made, ['notes', 'todo', 'calendar']);
    expect(find.text('todo'), findsOneWidget);
  });

  testWidgets('a screen offstage neither ticks nor keeps the focus', (tester) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    Widget stack(String current) => Directionality(
      textDirection: TextDirection.ltr,
      child: ScreenStack<String>(
        current: current,
        builder: (_, s) =>
            s == 'notes' ? Focus(focusNode: node, child: const _Counted('notes')) : _Counted(s),
      ),
    );
    await tester.pumpWidget(stack('notes'));
    node.requestFocus();
    await tester.pump();
    expect(node.hasFocus, isTrue);
    bool ticks() => TickerMode.valuesOf(tester.element(find.text('notes', skipOffstage: false))).enabled;
    expect(ticks(), isTrue);
    await tester.pumpWidget(stack('todo'));
    await tester.pump();
    expect(node.hasFocus, isFalse);
    await tester.pumpAndSettle();
    expect(ticks(), isFalse);
  });

  group('PageGlide', () {
    Widget glide(String id, {int? side, double top = 0, bool Function(Object)? keeps}) => Directionality(
      textDirection: TextDirection.ltr,
      child: PageGlide(id: id, side: side, top: top, keeps: keeps, child: _Counted(id)),
    );

    testWidgets('a page opened comes from the right, the one left goes and is gone', (tester) async {
      await tester.pumpWidget(glide('home'));
      final rest = tester.getTopLeft(find.text('home'));
      await tester.pumpWidget(glide('note', side: 1, top: 40));
      expect(find.text('note').hitTestable(), findsOneWidget, reason: 'takes taps at once');
      await tester.pump(const Duration(milliseconds: 40));
      expect(tester.getTopLeft(find.text('note')).dx, greaterThan(rest.dx));
      expect(tester.getTopLeft(find.text('home')).dx, lessThan(rest.dx));
      expect(tester.getTopLeft(find.text('home')).dy, rest.dy - 40, reason: 'where it was, under no bar');
      await tester.pumpAndSettle();
      expect(find.text('home', skipOffstage: false), findsNothing);
      expect(tester.getTopLeft(find.text('note')), rest);
      expect(_Counted.made, ['home', 'note'], reason: 'neither was made twice');
    });

    testWidgets('back comes from the left; without a side it is there at once', (tester) async {
      await tester.pumpWidget(glide('note'));
      await tester.pumpWidget(glide('home', side: -1));
      await tester.pump(const Duration(milliseconds: 40));
      expect(tester.getTopLeft(find.text('home')).dx, lessThan(0));
      await tester.pumpAndSettle();
      await tester.pumpWidget(glide('other'));
      expect(find.text('home', skipOffstage: false), findsNothing);
      expect(tester.getTopLeft(find.text('other')).dx, 0);
    });

    testWidgets('a page shown elsewhere isn’t kept as it leaves', (tester) async {
      await tester.pumpWidget(glide('a'));
      await tester.pumpWidget(glide('b', side: 1, keeps: (id) => id != 'a'));
      expect(find.text('a', skipOffstage: false), findsNothing);
      await tester.pumpAndSettle();
    });
  });
}

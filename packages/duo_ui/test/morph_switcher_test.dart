// MorphSwitcher keeps the child leaving as it was (internal 780): the same state to its end, under
// no taps, the one coming sizing the box.
import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A child that counts the states made of it.
class _Counted extends StatefulWidget {
  const _Counted(this.name, this.made, {super.key, this.height = 100});

  final String name;
  final List<String> made;
  final double height;

  @override
  State<_Counted> createState() => _CountedState();
}

class _CountedState extends State<_Counted> {
  @override
  void initState() {
    super.initState();
    widget.made.add(widget.name);
  }

  @override
  Widget build(BuildContext context) =>
      SizedBox(key: Key('box-${widget.name}'), width: 200, height: widget.height);
}

Widget _host(String name, List<String> made, {double height = 100}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(),
    child: Align(
      alignment: Alignment.topLeft,
      child: MorphSwitcher(
        child: _Counted(name, made, key: ValueKey(name), height: height),
      ),
    ),
  ),
);

void main() {
  testWidgets('the child leaving is the same to its end, under no taps; the one coming sizes the box', (
    tester,
  ) async {
    final made = <String>[];
    await tester.pumpWidget(_host('a', made));
    await tester.pumpWidget(_host('b', made, height: 60));
    await tester.pump(const Duration(milliseconds: 100));
    expect(made, ['a', 'b'], reason: 'the one leaving not built anew');
    expect(find.byKey(const Key('box-a')), findsOneWidget, reason: 'still leaving');
    final ignoring = tester.widgetList<IgnorePointer>(
      find.ancestor(of: find.byKey(const Key('box-a')), matching: find.byType(IgnorePointer)),
    );
    expect(ignoring.any((w) => w.ignoring), isTrue);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('box-a')), findsNothing);
    expect(tester.getSize(find.byType(MorphSwitcher)).height, 60);
    await tester.pumpWidget(_host('a', made));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(_host('b', made, height: 60));
    await tester.pumpAndSettle();
    expect(made, ['a', 'b', 'a', 'b'], reason: 'a child back again is a new one, once');
  });
}

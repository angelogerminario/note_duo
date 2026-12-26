import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {bool reduceMotion = false}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: Align(alignment: Alignment.topLeft, child: child),
  ),
);

/// A box of [height] that says when it is tapped and when it is gone.
class _Page extends StatefulWidget {
  const _Page(this.name, this.log, {super.key, this.height = 100});

  final String name;
  final List<String> log;
  final double height;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  @override
  void dispose() {
    widget.log.add('${widget.name} gone');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => widget.log.add('${widget.name} tapped'),
    child: SizedBox(width: 200, height: widget.height),
  );
}

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
    testWidgets('a panel\'s next page comes over the last, which takes no taps and then goes '
        '(${platform.name})', (tester) async {
      final log = <String>[];
      Widget page(String name, double height) => _host(
        LightMorphPages(
          child: _Page(name, log, key: ValueKey(name), height: height),
        ),
      );
      await tester.pumpWidget(page('a', 100));
      await tester.pumpWidget(page('b', 300));
      await tester.pump(const Duration(milliseconds: 60));
      final between = tester.getSize(find.byType(LightMorphPages)).height;
      expect(between, inExclusiveRange(100, 300), reason: 'growing to its height');
      await tester.tapAt(const Offset(100, 50));
      expect(log, ['b tapped']);
      await tester.pumpAndSettle();
      expect(log, ['b tapped', 'a gone']);
      expect(tester.getSize(find.byType(LightMorphPages)).height, 300);
    }, variant: TargetPlatformVariant.only(platform));

    testWidgets('what appears takes taps from the start, none as it goes, and says once it is gone '
        '(${platform.name})', (tester) async {
      final log = <String>[];
      Widget pill({required bool visible}) =>
          _host(Appear(visible: visible, onGone: () => log.add('over'), child: _Page('a', log)));
      await tester.pumpWidget(pill(visible: false));
      expect(find.byType(_Page), findsNothing);
      await tester.pumpWidget(pill(visible: true));
      await tester.tapAt(const Offset(100, 50));
      expect(log, ['a tapped']);
      await tester.pumpWidget(pill(visible: false));
      await tester.tapAt(const Offset(100, 50));
      await tester.pumpAndSettle();
      expect(find.byType(_Page), findsNothing);
      expect(log.where((l) => l == 'over'), hasLength(1));
      expect(log.where((l) => l == 'a tapped'), hasLength(1));

      await tester.pumpWidget(pill(visible: true));
      await tester.pumpAndSettle();
      expect(find.byType(_Page), findsOneWidget, reason: 'and comes back');
    }, variant: TargetPlatformVariant.only(platform));
  }

  testWidgets('a new look fades in over the last, the app at work under it', (tester) async {
    final log = <String>[];
    Widget app(int look, {bool reduceMotion = false}) => _host(
      LookFade(look: look, child: _Page('a', log)),
      reduceMotion: reduceMotion,
    );
    await tester.pumpWidget(app(1));
    await tester.pumpWidget(app(1));
    expect(tester.hasRunningAnimations, isFalse, reason: 'the same look');
    await tester.pumpWidget(app(2));
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.tapAt(const Offset(100, 50));
    expect(log, ['a tapped']);
    await tester.pumpWidget(app(3)); // another while it fades
    await tester.pumpAndSettle();
    await tester.pumpWidget(app(4, reduceMotion: true));
    expect(tester.hasRunningAnimations, isFalse);
    expect(log, ['a tapped'], reason: 'built once, never anew');
  });

  testWidgets('with Reduce Motion nothing moves', (tester) async {
    final log = <String>[];
    Widget pill({required bool visible}) =>
        _host(Appear(visible: visible, child: _Page('a', log)), reduceMotion: true);
    await tester.pumpWidget(pill(visible: false));
    await tester.pumpWidget(pill(visible: true));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(pill(visible: false));
    await tester.pump();
    expect(log, ['a gone']);
  });
}

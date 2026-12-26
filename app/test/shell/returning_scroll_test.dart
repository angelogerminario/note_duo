// ReturningScrollController: a page comes back to its place when its parts come late, and
// within itself when they never make it that long.
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/shell/returning_scroll.dart';

void main() {
  final rows = ValueNotifier(0);

  Future<ScrollController> pump(WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS; // bouncing, as on the phone
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final controller = ReturningScrollController(initialScrollOffset: 1000);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ValueListenableBuilder(
          valueListenable: rows,
          builder: (_, count, _) => ListView(
            controller: controller,
            children: [for (var i = 0; i < count; i++) SizedBox(height: 50, child: Text('Row $i'))],
          ),
        ),
      ),
    );
    return controller;
  }

  testWidgets('the page coming a few frames late: back at its place', (tester) async {
    rows.value = 2;
    final controller = await pump(tester);
    await tester.pump();
    await tester.pump();
    rows.value = 100;
    await tester.pumpAndSettle();
    expect(controller.offset, 1000);
  });

  testWidgets('a page that stays short: within it once the wait is over', (tester) async {
    rows.value = 2;
    final controller = await pump(tester);
    await tester.pumpAndSettle();
    expect(controller.offset, controller.position.maxScrollExtent);
  });
}

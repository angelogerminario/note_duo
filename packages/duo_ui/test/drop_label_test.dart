// The label beside a drag stays in the window and clear of the pointer.
import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('beside the pointer, inside the window at every corner', (tester) async {
    tester.view
      ..physicalSize = const Size(400, 300)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final at in const [
      Offset(200, 150),
      Offset.zero,
      Offset(399, 299),
      Offset(399, 0),
      Offset(0, 299),
    ]) {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: FBasicTheme(
            data: FTheme.neutral.light.desktop,
            child: DropLabel.beside(at, child: const DropLabel('Add 3 files to Travel')),
          ),
        ),
      );
      final label = tester.getRect(find.byType(DropLabel));
      expect((Offset.zero & const Size(400, 300)).intersect(label), label);
      expect(label.contains(at), isFalse, reason: '$at');
    }
  });
}

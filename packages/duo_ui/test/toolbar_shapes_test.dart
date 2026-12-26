// The toolbars' corners: Apple's continuous corners (a rounded
// superellipse) for the toolbar's bar (the note's, and the canvas's bars, made of the same
// parts), and for the buttons' pressed and lit fills, concentric with the bar: the button's
// radius is the bar's less the inset.
import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Future<BuildContext> _pump(WidgetTester tester, Widget child) async {
  late BuildContext seen;
  await tester.pumpWidget(
    FBasicTheme(
      data: appTheme(const ThemeOptions(), Brightness.light, TargetPlatform.iOS),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: Builder(
            builder: (context) {
              seen = context;
              return child;
            },
          ),
        ),
      ),
    ),
  );
  return seen;
}

BorderRadius _radiusOf(ShapeBorder shape) {
  expect(shape, isA<RoundedSuperellipseBorder>());
  return (shape as RoundedSuperellipseBorder).borderRadius as BorderRadius;
}

void main() {
  testWidgets('the note toolbar: a superellipse bar, the lit fill concentric inside it', (tester) async {
    final context = await _pump(
      tester,
      ToolbarPill(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ToolbarButton(icon: const Icon(FLucideIcons.bold), label: 'Bold', onPress: () {}, lit: true),
          ],
        ),
      ),
    );
    final bar = ToolbarMetrics.barRadius(context);
    expect(bar, context.theme.style.borderRadius.lg);
    expect(tester.widget<ClipRSuperellipse>(find.byType(ClipRSuperellipse)).borderRadius, bar);
    final pill = tester.widget<Container>(
      find.descendant(of: find.byType(ToolbarPill), matching: find.byType(Container)).first,
    );
    expect(_radiusOf((pill.foregroundDecoration! as ShapeDecoration).shape), bar);

    final fill = tester.widget<AnimatedContainer>(find.byType(AnimatedContainer));
    final button = _radiusOf((fill.decoration! as ShapeDecoration).shape);
    expect(button, bar - const BorderRadius.all(Radius.circular(ToolbarMetrics.inset)));
    expect(button, ToolbarMetrics.buttonRadius(context));
    await tester.pump(const Duration(milliseconds: 300));
  });
}

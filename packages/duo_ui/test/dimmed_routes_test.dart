import 'dart:async';

import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// What is behind a dialog or a sheet is dimmed by a plain colour over the whole window: a backdrop
// filter sees only its own layer, so with a web card on the screen it missed some (internal 1617).

Future<BuildContext> _app(WidgetTester tester) async {
  late BuildContext page;
  await tester.pumpWidget(
    WidgetsApp(
      color: const Color(0xffffffff),
      builder: (context, child) => FBasicTheme(
        data: appTheme(const ThemeOptions(), Brightness.light, TargetPlatform.macOS),
        child: child!,
      ),
      onGenerateRoute: (settings) => PageRouteBuilder<void>(
        settings: settings,
        pageBuilder: (context, _, _) {
          page = context;
          return const SizedBox.expand();
        },
      ),
    ),
  );
  return page;
}

void main() {
  final opened = <String, Future<void> Function(BuildContext)>{
    'a dialog': (context) => showMessage(context, title: 'Title', message: 'Words'),
    'a sheet': (context) => showAppSheet<void>(context: context, builder: (_) => const Text('Words')),
  };
  for (final MapEntry(key: name, value: open) in opened.entries) {
    testWidgets('$name dims the whole window with no filter; a tap outside closes it', (tester) async {
      final page = await _app(tester);
      unawaited(open(page));
      await tester.pumpAndSettle();
      expect(find.text('Words'), findsOneWidget);

      const dim = Key('route-dim');
      final layer = find.byKey(dim);
      expect(tester.getRect(layer), Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio);
      expect(tester.widget<ColoredBox>(layer).color.a, inExclusiveRange(0, 1));
      expect(
        tester
            .widget<FadeTransition>(find.ancestor(of: layer, matching: find.byType(FadeTransition)).first)
            .opacity
            .value,
        1,
      );
      expect(find.byType(BackdropFilter), findsNothing);
      expect(tester.layers.whereType<BackdropFilterLayer>(), isEmpty);

      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('Words'), findsNothing);
      expect(layer, findsNothing);
    });
  }
}

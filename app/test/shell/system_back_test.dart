// Android's Back (internal 1285): the same as the page's ‹, and it leaves the app only from Home.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  /// Presses Back; whether the app kept it (false: the app is left).
  Future<bool> back(WidgetTester tester) async {
    final kept = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    return kept;
  }

  final home = find.byKey(const Key('home-page'));

  testWidgets('a phone: Back goes from a note to Home, from To-do to Notes, then leaves the app', (
    tester,
  ) async {
    await pumpNoteDuo(tester, await hostWith({'Plan.md': '# Plan\n\nThe roadmap.'}), alphaOpen());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-file-Plan.md')));
    await tester.pumpAndSettle();
    expect(home, findsNothing);
    expect(await back(tester), isTrue);
    expect(home, findsOneWidget);

    await tester.tap(find.bySemanticsLabel('To-do').last);
    await tester.pumpAndSettle();
    expect(home, findsNothing);
    expect(await back(tester), isTrue);
    expect(home, findsOneWidget);

    expect(await back(tester), isFalse, reason: 'nothing left to go back to');
    await closeApp(tester);
  });

  testWidgets('with room: Back goes to the tab\'s page before', (tester) async {
    await pumpNoteDuo(
      tester,
      await hostWith({'Plan.md': '# Plan\n\nThe roadmap.'}),
      alphaOpen(),
      size: const Size(1100, 900),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-file-Plan.md')));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Plan');
    expect(await back(tester), isTrue);
    expect(home, findsOneWidget);
    expect(await back(tester), isFalse);
    await closeApp(tester);
  });
}

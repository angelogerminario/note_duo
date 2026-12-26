import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/features/gallery/design_gallery.dart';

const gallery = DesignGallery(buildStamp: '');

Future<void> pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1180, 2400);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const ProviderScope(child: NoteDuoApp(home: gallery)));
  await tester.pumpAndSettle();
}

/// Scrolls the gallery (built lazily) until [finder] is on screen, then taps it.
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  final page = find
      .descendant(of: find.byKey(const Key('design-gallery')), matching: find.byType(Scrollable))
      .first;
  // From the top: it only looks downwards.
  tester.state<ScrollableState>(page).position.jumpTo(0);
  await tester.pump();
  await tester.scrollUntilVisible(finder, 200, scrollable: page, maxScrolls: 200);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  Future<void> pick(WidgetTester tester, AccentColor accent) async {
    ProviderScope.containerOf(
      tester.element(find.byType(DesignGallery)),
    ).read(appearanceProvider.notifier).change((o) => o.copyWith(accent: accent));
    await tester.pumpAndSettle();
  }

  testWidgets('the gallery renders in every accent; the theme options switch the app', (tester) async {
    await pumpApp(tester);
    expect(find.text('Design'), findsOneWidget);
    FThemeData forui() => FTheme.of(tester.element(find.byKey(const Key('design-gallery'))));
    final page = forui().colors.background;
    await tapVisible(tester, find.byKey(const Key('theme-mode-2'))); // Dark
    expect(forui().colors.brightness, Brightness.dark);
    for (final accent in AccentColor.values.reversed.skip(1)) {
      await pick(tester, accent);
      expect(tester.takeException(), isNull);
    }
    await pick(tester, AccentColor.red);
    expect(forui().colors.primary, AccentColor.red.primary(Brightness.dark));
    expect(tester.takeException(), isNull);
    await tapVisible(tester, find.byKey(const Key('theme-mode-1'))); // Light
    expect(forui().colors.background, page);
  });

  testWidgets('command palette, toast and dialog open', (tester) async {
    await pumpApp(tester);
    await tapVisible(tester, find.byKey(const Key('open-palette')));
    expect(find.text('Sync Now'), findsOneWidget);
    await tester.enterText(find.byType(EditableText).last, 'meet');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Sync Now'), findsNothing);
    await tester.tap(find.text('Meeting notes').last);
    await tester.pumpAndSettle();
    expect(find.text('Meeting notes'), findsNothing, reason: 'the palette closed');

    await tapVisible(tester, find.text('Toast'));
    expect(find.text('Synced'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await tapVisible(tester, find.text('Dialog'));
    expect(find.text('Move to Trash?'), findsOneWidget);
    // The dialog's Cancel: the last (the gallery's ConfirmAlert has one too).
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(find.text('Move to Trash?'), findsNothing);
    // Let the toast's display timer run out.
    await tester.pump(const Duration(seconds: 6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the sheet closes; the menu and the card’s context menu open', (tester) async {
    await pumpApp(tester);
    await tapVisible(tester, find.byKey(const Key('open-sheet')));
    expect(find.text('A sheet'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('A sheet'), findsNothing);

    await tapVisible(tester, find.byKey(const Key('open-menu')));
    expect(find.byKey(const Key('gallery-menu')), findsOneWidget);
    expect(find.text('Move to Trash'), findsOneWidget);
    await tester.tap(find.text('Pin'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('gallery-menu')), findsNothing, reason: 'a pick closes it');

    await tester.longPress(find.text('A card'));
    await tester.pumpAndSettle();
    expect(find.text('Rename'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

// How menus, sheets and dialogs open (internal DESIGN §9): a menu is the app's own everywhere, phones
// included (it opens by its button, or at the finger or the pointer for a context menu, flipped near the
// window's edges; a submenu is a page in it); a panel on a phone is forui's modal sheet from the bottom, and
// on an iPad a window in the middle of the screen (internal 419); a dialog is forui's.
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/features/gallery/design_gallery.dart';

/// Whether [text] is in the app's menu.
bool inMenu(WidgetTester tester, String text) =>
    find.ancestor(of: find.text(text), matching: find.byType(MenuEntry)).evaluate().isNotEmpty;

/// The menu's box around [text].
Rect menuRect(WidgetTester tester, String text) =>
    tester.getRect(find.ancestor(of: find.text(text), matching: find.byType(FItemGroup)).last);

/// The gallery in a phone-wide window, or an iPad's in full screen when [wide].
Future<void> pumpGallery(WidgetTester tester, TargetPlatform platform, {bool wide = false}) async {
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  tester.view.physicalSize = wide ? const Size(1668, 2388) : const Size(1180, 2400);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    const ProviderScope(
      child: NoteDuoApp(home: DesignGallery(buildStamp: '')),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tapInGallery(WidgetTester tester, Finder finder, {bool long = false}) async {
  final page = find
      .descendant(of: find.byKey(const Key('design-gallery')), matching: find.byType(Scrollable))
      .first;
  // From the top: it only looks downwards.
  tester.state<ScrollableState>(page).position.jumpTo(0);
  await tester.pump();
  await tester.scrollUntilVisible(finder, 200, scrollable: page, maxScrolls: 200);
  await tester.pumpAndSettle();
  long ? await tester.longPress(finder) : await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> dismiss(WidgetTester tester) async {
  await tester.tapAt(const Offset(10, 10));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('on a phone, menus open by their button, panels are sheets', (tester) async {
    await pumpGallery(tester, TargetPlatform.iOS);

    await tapInGallery(tester, find.byKey(const Key('open-menu')));
    expect(inMenu(tester, 'Rename'), isTrue, reason: 'the menu, not a sheet');
    expect(find.byType(FModalSheetRoute<void>), findsNothing);
    expect(find.byKey(const Key('sheet-grabber')), findsNothing);
    final button = tester.getRect(find.byKey(const Key('open-menu')));
    final menu = menuRect(tester, 'Rename');
    expect(menu.top >= button.bottom || menu.bottom <= button.top, isTrue, reason: 'beside its button');
    // A submenu shows in the menu in place of its page, with a row back.
    await tester.tap(find.text('Move to'));
    await tester.pumpAndSettle();
    expect(find.text('Inbox'), findsOneWidget);
    expect(find.text('Rename'), findsNothing);
    await tester.tap(find.byKey(const Key('menu-back')));
    await tester.pumpAndSettle();
    expect(find.text('Rename'), findsOneWidget);
    // An item closes the menu.
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    expect(find.text('Rename'), findsNothing);

    await tapInGallery(tester, find.byKey(const Key('open-sheet')));
    expect(find.text('A sheet'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    // A long press: the context menu at the finger.
    await tapInGallery(tester, find.text('A card'), long: true);
    expect(inMenu(tester, 'Move to Trash'), isTrue);
    final finger = tester.getCenter(find.text('A card'));
    final context = menuRect(tester, 'Move to Trash');
    expect(context.left, inInclusiveRange(finger.dx - 260, finger.dx + 16));
    expect(context.top - finger.dy < 16 || finger.dy - context.bottom < 16, isTrue, reason: '$context');
    await dismiss(tester);
  });

  testWidgets('on the folded Duo a sheet leaves the strip on the right free', (
    tester,
  ) async {
    await pumpGallery(tester, TargetPlatform.iOS);
    // The Duo folded: 461 wide, a strip the system keeps on the right.
    tester.view
      ..physicalSize = const Size(922, 1800)
      ..padding = const FakeViewPadding(top: 94, right: 80, bottom: 68)
      ..viewPadding = const FakeViewPadding(top: 94, right: 80, bottom: 68);
    await tester.pumpAndSettle();
    await tapInGallery(tester, find.byKey(const Key('open-sheet')));
    final sheet = tester.getRect(find.byKey(const Key('app-sheet')));
    expect(sheet.right, lessThanOrEqualTo(461 - 40), reason: 'clear of the strip');
    expect(sheet.left, 0, reason: 'from the left edge');
    expect(sheet.bottom, 900, reason: 'down to the bottom');
    expect(find.text('Close').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app-sheet')), findsNothing);
  });

  testWidgets('on the Mac, menus open, close on an item', (tester) async {
    await pumpGallery(tester, TargetPlatform.macOS);
    await tapInGallery(tester, find.byKey(const Key('open-menu')));
    expect(inMenu(tester, 'Rename'), isTrue);
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    expect(find.text('Rename'), findsNothing);
  });

  testWidgets('on an iPad in a regular window, menus and their submenus are the same', (tester) async {
    await pumpGallery(tester, TargetPlatform.iOS, wide: true);
    await tapInGallery(tester, find.byKey(const Key('open-menu')));
    expect(inMenu(tester, 'Rename'), isTrue);
    await tester.tap(find.text('Move to'));
    await tester.pumpAndSettle();
    expect(find.text('Inbox'), findsOneWidget);
    expect(inMenu(tester, 'Inbox'), isTrue);
    await tester.tap(find.text('Inbox'));
    await tester.pumpAndSettle();
    expect(find.text('Inbox'), findsNothing);
    expect(find.text('Rename'), findsNothing, reason: 'an item in a submenu closes the whole menu');

    // A long press opens the context menu where the finger is, to its right (and below it:
    // the card is in the window's upper half).
    await tapInGallery(tester, find.text('A card'), long: true);
    expect(inMenu(tester, 'Move to Trash'), isTrue);
    final finger = tester.getCenter(find.text('A card'));
    final menu = menuRect(tester, 'Move to Trash');
    expect(menu.left, inInclusiveRange(finger.dx, finger.dx + 16));
    expect(finger.dy, lessThan(tester.view.physicalSize.height / tester.view.devicePixelRatio / 2));
    expect(menu.top, inInclusiveRange(finger.dy, finger.dy + 16));
    await dismiss(tester);

    // Near the window's right edge it opens to the finger's left, still below it.
    final box = tester.getRect(find.ancestor(of: find.text('A card'), matching: find.byType(FCard)));
    final edge = Offset(box.right - 20, box.center.dy);
    await tester.longPressAt(edge);
    await tester.pumpAndSettle();
    final flipped = menuRect(tester, 'Move to Trash');
    expect(flipped.right, inInclusiveRange(edge.dx - 16, edge.dx));
    expect(flipped.top, inInclusiveRange(edge.dy, edge.dy + 16));
    await dismiss(tester);
  });

  testWidgets('on an iPad, a panel is a window in the middle of the screen, as tall as it is', (
    tester,
  ) async {
    // No sheet slides in from the right.
    await pumpGallery(tester, TargetPlatform.iOS, wide: true);
    await tapInGallery(tester, find.byKey(const Key('open-sheet')));
    expect(find.byKey(const Key('floating-window')), findsOneWidget);
    expect(find.byType(FModalSheetRoute<void>), findsNothing);
    expect(ModalRoute.of(tester.element(find.text('Close'))), isA<FDialogRoute<void>>());
    expect(find.byKey(const Key('sheet-grabber')), findsNothing);
    // Its title once, in the title bar; the page's own (whose back closes it) is left out.
    expect(find.text('A sheet'), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const Key('floating-window-title')), matching: find.text('A sheet')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('panel-back')), findsNothing);
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final window = tester.getRect(find.byKey(const Key('floating-window')));
    expect(window.center.dx, moreOrLessEquals(screen.width / 2, epsilon: 1));
    expect(window.center.dy, moreOrLessEquals(screen.height / 2, epsilon: 1));
    expect(window.height, lessThan(kPanelWindowSize.height / 2), reason: 'a few lines: a short window');
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('floating-window')), findsNothing);
  });

  testWidgets('the dialog is forui’s, over the app', (tester) async {
    await pumpGallery(tester, TargetPlatform.iOS);
    await tapInGallery(tester, find.text('Dialog'));
    expect(ModalRoute.of(tester.element(find.text('Move to Trash?'))), isA<FDialogRoute<void>>());
    await tester.tap(find.text('Cancel').last); // the dialog's (the gallery's ConfirmAlert has one)
    await tester.pumpAndSettle();
    expect(find.text('Move to Trash?'), findsNothing);
  });
}

// A panel's header has one title, its page in front's: a sheet's top row on a phone (the
// title, the way back, a big round ×; the row drags the sheet down), a window's title bar on
// a big screen. A sheet stops short of the folded Duo's strip.
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/design/design.dart';

Finder key(String k) => find.byKey(Key(k));

/// The app with one button that opens a panel of two pages, on iOS in a [size] screen with
/// [padding] as its safe area.
Future<void> pumpPanel(
  WidgetTester tester,
  Size size, {
  EdgeInsets padding = EdgeInsets.zero,
  Widget Function(VoidCallback close)? page,
}) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  final fake = FakeViewPadding(
    left: padding.left * 2,
    top: padding.top * 2,
    right: padding.right * 2,
    bottom: padding.bottom * 2,
  );
  tester.view
    ..padding = fake
    ..viewPadding = fake;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: NoteDuoApp(
        home: Builder(
          builder: (context) => Center(
            child: FButton(
              key: const Key('open'),
              mainAxisSize: .min,
              onPress: () =>
                  openScrollingPanel<void>(context, title: 'Things', page ?? (close) => const _Pages()),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(key('open'));
  await tester.pumpAndSettle();
}

class _Pages extends StatefulWidget {
  const _Pages();

  @override
  State<_Pages> createState() => _PagesState();
}

class _PagesState extends State<_Pages> {
  var _detail = false;

  void _back() => setState(() => _detail = false);

  @override
  Widget build(BuildContext context) => LightMorphPages(
    child: KeyedSubtree(
      key: ValueKey(_detail),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _detail
            ? [PanelTitle('Detail', onBack: _back), const Text('The detail.', key: Key('detail'))]
            : [
                const PanelTitle('Things'),
                FButton(
                  key: const Key('next'),
                  onPress: () => setState(() => _detail = true),
                  child: const Text('Next'),
                ),
              ],
      ),
    ),
  );
}

void main() {
  const phone = Size(402, 874);
  const phoneArea = EdgeInsets.only(top: 62, bottom: 34);
  final header = key('sheet-header');
  Finder inHeader(Finder finder) => find.descendant(of: header, matching: finder);

  testWidgets('a phone: the sheet\'s top row has the page\'s title and a big round ×, no grabber; '
      'a page opened from it puts its title there, with the way back', (tester) async {
    await pumpPanel(tester, phone, padding: phoneArea);
    expect(key('sheet-grabber'), findsNothing);
    expect(inHeader(find.text('Things')), findsOneWidget);
    expect(find.text('Things'), findsOneWidget, reason: 'once: not in the page too');
    final close = tester.getRect(key('sheet-close'));
    expect(close.width, close.height);
    expect(close.width, greaterThanOrEqualTo(44), reason: 'big enough to see and hit');
    expect(close.center.dy, moreOrLessEquals(tester.getRect(find.text('Things')).center.dy, epsilon: 1));
    expect(close.right, greaterThan(phone.width - 24), reason: 'at the top right');
    expect(key('panel-back'), findsNothing);

    await tester.tap(key('next'));
    await tester.pumpAndSettle();
    expect(inHeader(find.text('Detail')), findsOneWidget);
    expect(find.text('Things'), findsNothing, reason: 'one title at a time');
    expect(find.text('Detail'), findsOneWidget);
    expect(inHeader(key('panel-back')), findsOneWidget);
    await tester.tap(key('panel-back'));
    await tester.pumpAndSettle();
    expect(inHeader(find.text('Things')), findsOneWidget);
    expect(key('panel-back'), findsNothing);

    await tester.tap(key('sheet-close'));
    await tester.pumpAndSettle();
    expect(header, findsNothing);
  });

  for (final (name, size, area, x) in [
    ('a sheet', phone, phoneArea, 'sheet-close'),
    ('a window', const Size(1180, 820), EdgeInsets.zero, 'floating-window-close'),
  ]) {
    testWidgets('$name with a form: Cancel and Add in place of the ×, Add off until it can', (tester) async {
      final ready = ValueNotifier(false);
      addTearDown(ready.dispose);
      var added = 0;
      await pumpPanel(
        tester,
        size,
        padding: area,
        page: (close) => ValueListenableBuilder(
          valueListenable: ready,
          builder: (context, can, _) => PanelTitle(
            'New Thing',
            cancel: PanelAction('Cancel', (_) => close(), key: const Key('cancel')),
            done: PanelAction('Add', can ? (_) => added++ : null, key: const Key('add')),
          ),
        ),
      );
      expect(find.text('New Thing'), findsOneWidget);
      expect(key(x), findsNothing);
      for (final word in ['Cancel', 'Add']) {
        final text = tester.renderObject<RenderParagraph>(find.text(word));
        expect(
          text.size.height,
          greaterThanOrEqualTo(text.getMaxIntrinsicHeight(double.infinity)),
          reason: '$word whole',
        );
      }
      await tester.tap(key('add'));
      await tester.pumpAndSettle();
      expect(added, 0);
      ready.value = true;
      await tester.pumpAndSettle();
      await tester.tap(key('add'));
      await tester.pumpAndSettle();
      expect(added, 1);
      await tester.tap(key('cancel'));
      await tester.pumpAndSettle();
      expect(find.text('New Thing'), findsNothing);
    });
  }

  testWidgets('a page about one thing: its whole name in the header, and the ×', (tester) async {
    const name = 'A long name of an event that takes more than one line of the header';
    await pumpPanel(
      tester,
      phone,
      padding: phoneArea,
      page: (close) => const PanelTitle(name, mark: Color(0xFF00FF00)),
    );
    expect(inHeader(find.text(name)), findsOneWidget);
    expect(tester.renderObject<RenderParagraph>(find.text(name)).didExceedMaxLines, isFalse);
    await tester.tap(key('sheet-close'));
    await tester.pumpAndSettle();
    expect(header, findsNothing);
  });

  testWidgets('a drag down on the top row closes the sheet', (tester) async {
    await pumpPanel(tester, phone, padding: phoneArea);
    await tester.drag(find.text('Things'), const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(header, findsNothing);
  });

  testWidgets('the Duo folded: the sheet stops short of the strip on the right', (
    tester,
  ) async {
    const duo = Size(461, 1000), strip = 84.0;
    await pumpPanel(tester, duo, padding: const EdgeInsets.only(right: strip, bottom: 20));
    final pad = 16 * SizeScale.of(tester.element(key('next')));
    final end = duo.width - strip - pad;
    expect(tester.getRect(key('next')).right, moreOrLessEquals(end, epsilon: 0.5));
    expect(tester.getRect(key('sheet-close')).right, moreOrLessEquals(end, epsilon: 0.5));
  });

  testWidgets('a big screen: the window\'s title bar has the page in front\'s title and its way back', (
    tester,
  ) async {
    await pumpPanel(tester, const Size(1180, 820), padding: const EdgeInsets.only(top: 24, bottom: 20));
    final bar = key('floating-window-title');
    expect(find.descendant(of: bar, matching: find.text('Things')), findsOneWidget);
    expect(find.text('Things'), findsOneWidget);
    expect(header, findsNothing, reason: 'a window, not a sheet');

    await tester.tap(key('next'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: bar, matching: find.text('Detail')), findsOneWidget);
    expect(find.text('Things'), findsNothing);
    expect(find.text('Detail'), findsOneWidget);
    expect(find.descendant(of: bar, matching: key('panel-back')), findsOneWidget);
    await tester.tap(key('panel-back'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: bar, matching: find.text('Things')), findsOneWidget);
    expect(key('panel-back'), findsNothing);
  });
}

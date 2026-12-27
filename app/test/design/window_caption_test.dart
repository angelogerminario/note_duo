// The desktop's title bar folded into the app's top band (internal DESIGN §9, Window chrome): the
// band as top padding, moving and zooming the window from it, the app's own window buttons
// on Windows and Linux. The runner is a fake (FakeWindowChrome).
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/platform/window_chrome.dart';

import '../bootstrap/support.dart' show FakeWindowChrome;

/// What the screen saw: its top padding and the caption.
class _Seen {
  double top = -1;
  WindowCaption? caption;
  ({double height, double centerY})? band;
}

/// A screen with, in the band, a "tab" that takes drags and a button; the rest is empty.
Future<_Seen> _pump(WidgetTester tester, WindowChrome chrome, {void Function()? onPressed}) async {
  tester.view.physicalSize = const Size(1000, 700) * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final seen = _Seen();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [windowChromeProvider.overrideWithValue(chrome)],
      child: WidgetsApp(
        color: const Color(0xFF000000),
        pageRouteBuilder: <T>(settings, builder) =>
            PageRouteBuilder<T>(settings: settings, pageBuilder: (context, _, _) => builder(context)),
        localizationsDelegates: const [FLocalizations.delegate],
        // forui's layer above the host, as the app's (its window buttons are forui's).
        builder: (context, child) => FBasicTheme(
          data: FTheme.neutral.light.desktop,
          child: WindowCaptionHost(child: child!),
        ),
        home: Builder(
          builder: (context) {
            seen
              ..top = MediaQuery.paddingOf(context).top
              ..caption = WindowCaption.maybeOf(context)
              ..band = WindowCaption.bandOf(context);
            // A screen's background, as a Scaffold's: clicks on it stop there (not at the route's
            // barrier under it).
            return Stack(
              children: [
                const Positioned.fill(child: ColoredBox(color: Color(0xFFFFFFFF))),
                Positioned(
                  left: 300,
                  top: 4,
                  width: 120,
                  height: 30,
                  child: GestureDetector(
                    key: const Key('tab'),
                    onPanStart: (_) {},
                    child: const ColoredBox(color: Color(0xFF2196F3)),
                  ),
                ),
                Positioned(
                  left: 500,
                  top: 4,
                  child: FButton(
                    key: const Key('button'),
                    variant: .ghost,
                    mainAxisSize: .min,
                    onPress: onPressed,
                    child: const Text('B'),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return seen;
}

/// A mouse click at [at], pressed at [time].
Future<void> _click(WidgetTester tester, Offset at, Duration time) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.down(at, timeStamp: time);
  await mouse.up(timeStamp: time + const Duration(milliseconds: 40));
  await mouse.removePointer();
  await tester.pump();
}

Future<void> _mouseDrag(WidgetTester tester, Offset from) async {
  await tester.dragFrom(from, const Offset(80, 30), kind: PointerDeviceKind.mouse);
  await tester.pump();
}

void main() {
  testWidgets('the Mac: the band is as tall as the tab row; screens get it as top padding', (tester) async {
    final chrome = FakeWindowChrome();
    final seen = await _pump(tester, chrome);
    final band = seen.band!;
    expect(chrome.laidOut, band);
    expect(band.centerY, lessThan(band.height)); // centred on the tabs, under the page's gap
    expect(seen.top, band.height);
    expect(seen.caption!.side, CaptionSide.leading);
    expect(seen.caption!.extent, greaterThan(71)); // the traffic lights' end and a gap
    expect(find.byKey(const Key('window-buttons')), findsNothing); // the Mac draws its own
  });

  testWidgets('a drag in the band moves the window; a tab\'s own drag and the page below don\'t', (
    tester,
  ) async {
    final chrome = FakeWindowChrome();
    final seen = await _pump(tester, chrome);
    await _mouseDrag(tester, const Offset(150, 10));
    expect(chrome.calls, ['drag']);
    await _mouseDrag(tester, tester.getCenter(find.byKey(const Key('tab'))));
    await _mouseDrag(tester, Offset(150, seen.band!.height + 20));
    expect(chrome.calls, ['drag']);
  });

  testWidgets('a double click on the empty band zooms; on a button it\'s two presses, not delayed', (
    tester,
  ) async {
    var pressed = 0;
    final chrome = FakeWindowChrome();
    await _pump(tester, chrome, onPressed: () => pressed++);
    final button = tester.getCenter(find.byKey(const Key('button')));
    await _click(tester, button, const Duration(seconds: 1));
    expect(pressed, 1); // at once: nothing waits for a second click
    await _click(tester, button, const Duration(seconds: 1, milliseconds: 150));
    expect(pressed, 2);
    expect(chrome.calls, isEmpty);

    const empty = Offset(150, 12);
    await _click(tester, empty, const Duration(seconds: 3));
    await _click(tester, empty, const Duration(seconds: 3, milliseconds: 150));
    expect(chrome.calls, ['doubleClick']);
    // Too slow, or far apart: two clicks.
    await _click(tester, empty, const Duration(seconds: 5));
    await _click(tester, empty, const Duration(seconds: 6));
    await _click(tester, empty + const Offset(150, 0), const Duration(seconds: 6, milliseconds: 100));
    expect(chrome.calls, ['doubleClick']);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('full screen hides the band; leaving brings it back', (tester) async {
    final chrome = FakeWindowChrome();
    final seen = await _pump(tester, chrome);
    chrome.setFullScreen(true);
    await tester.pumpAndSettle();
    expect((seen.top, seen.caption), (0, null));
    chrome.setFullScreen(false);
    await tester.pumpAndSettle();
    expect(seen.top, seen.band!.height);
  });

  testWidgets('a runner that keeps its title bar (iOS, no runner support): nothing changes', (tester) async {
    final seen = await _pump(tester, FakeWindowChrome(keepsTitleBar: true));
    expect((seen.top, seen.caption), (0, null));
    await _mouseDrag(tester, const Offset(150, 10));
  });

  testWidgets('Windows: the app\'s own buttons at the top right corner, as tall as the band', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final chrome = FakeWindowChrome(end: null);
    final seen = await _pump(tester, chrome);
    expect(seen.caption!.side, CaptionSide.trailing);
    final buttons = find.byKey(const Key('window-buttons'));
    expect(tester.getTopRight(buttons), const Offset(1000, 0));
    expect(tester.getSize(buttons).height, seen.band!.height);
    final width = CaptionButtons.widthOf(tester.element(buttons));
    expect(seen.caption!.extent, greaterThan(width));
    for (final key in ['window-minimize', 'window-maximize', 'window-close']) {
      await tester.tap(find.byKey(Key(key)), kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(chrome.calls, ['minimize', 'maximize', 'close']);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Windows, its title bar kept: it is told whether the app is dark', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final chrome = FakeWindowChrome(keepsTitleBar: true);
    await _pump(tester, chrome);
    await tester.pumpAndSettle();
    expect(chrome.calls, ['light']);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('the app under the band isn’t built anew when the band comes, or goes in full screen', (
    tester,
  ) async {
    final chrome = FakeWindowChrome();
    _Started.count = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [windowChromeProvider.overrideWithValue(chrome)],
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(size: Size(1000, 700)),
            child: FBasicTheme(
              data: FTheme.neutral.light.desktop,
              child: const WindowCaptionHost(child: _Started()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(chrome.laidOut, isNotNull);
    for (final on in [true, false]) {
      chrome.setFullScreen(on);
      await tester.pumpAndSettle();
    }
    expect(_Started.count, 1);
  });
}

class _Started extends StatefulWidget {
  const _Started();

  static int count = 0;

  @override
  State<_Started> createState() => _StartedState();
}

class _StartedState extends State<_Started> {
  @override
  void initState() {
    super.initState();
    _Started.count++;
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

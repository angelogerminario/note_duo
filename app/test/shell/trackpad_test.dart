// A swipe on a Mac's trackpad, replayed over a menu, Settings, the sidebar and a long note: what one sees goes
// the way of the fingers, slows down after them, and never leaps or turns back, however unevenly the events come.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/editor/view/editor_page.dart';
import 'package:note_duo/features/settings/settings_scroll.dart';

import '../editor/support.dart';
import 'support.dart';

/// The way of the fingers at each event, one every 8 ms.
const _way = [2.0, 6.0, 14.0, 24.0, 32.0, 36.0, 34.0, 30.0, 26.0, 22.0];

/// When each event comes, in µs after the one before: evenly, or one late with the next right behind it.
const _evenly = [8000, 8000, 8000, 8000, 8000, 8000, 8000, 8000, 8000, 8000];
const _unevenly = [8000, 8000, 8000, 8000, 8000, 8000, 8000, 15800, 200, 8000];

/// The texts of the scroll view and where they are on the screen.
Map<RenderParagraph, double> _texts(WidgetTester tester, Finder scrollable) => {
  for (final box in tester.renderObjectList<RenderParagraph>(
    find.descendant(of: scrollable, matching: find.byType(RichText)),
  ))
    if (box.attached && box.hasSize) box: box.localToGlobal(Offset.zero).dy,
};

/// How far the texts moved up since [before]: most of them (a stuck row stays where it is).
double? _moved(Map<RenderParagraph, double> before, Map<RenderParagraph, double> now) {
  final by = [
    for (final MapEntry(key: box, value: y) in now.entries)
      if (before[box] case final was?) was - y,
  ]..sort();
  return by.isEmpty ? null : by[by.length ~/ 2];
}

/// Swipes over [scrollable], the page going [down] or up, and checks each frame until it rests.
Future<void> _swipe(
  WidgetTester tester,
  Finder scrollable, {
  List<int> gaps = _evenly,
  bool down = true,
  double hard = 1,
  int frames = 250,
}) async {
  final at = tester.getCenter(scrollable), sign = down ? 1 : -1;
  final fingers = await tester.createGesture(kind: PointerDeviceKind.trackpad);
  var time = Duration.zero, pan = 0.0, last = double.infinity, went = 0.0;
  var texts = _texts(tester, scrollable);
  final fastest = _way.reduce(math.max) * hard;
  final seen = <double>[];
  final position = tester.state<ScrollableState>(scrollable).position;
  var over = false, pixels = position.pixels;

  Future<void> frame({required bool held}) async {
    await tester.pump(const Duration(milliseconds: 8));
    final now = _texts(tester, scrollable);
    // No text of the frame before left: a leap, as far as the list says.
    final moved = (_moved(texts, now) ?? position.pixels - pixels) * sign;
    texts = now;
    pixels = position.pixels;
    went += moved;
    seen.add(moved);
    expect(moved, lessThan(fastest + 1), reason: 'leapt: ${seen.map((s) => s.toStringAsFixed(1))}');
    // Over the end it springs back.
    if (position.outOfRange || over) {
      over = true;
      return;
    }
    expect(moved, greaterThan(-0.6), reason: 'turned back: ${seen.map((s) => s.toStringAsFixed(1))}');
    if (!held) {
      expect(moved, lessThan(last + 1), reason: 'sped up: ${seen.map((s) => s.toStringAsFixed(1))}');
      last = moved;
    }
  }

  await fingers.panZoomStart(at, timeStamp: time);
  for (final (i, way) in _way.indexed) {
    time += Duration(microseconds: gaps[i]);
    pan -= way * hard * sign;
    await fingers.panZoomUpdate(at, pan: Offset(0, pan), timeStamp: time);
    await frame(held: true);
  }
  await fingers.panZoomEnd(timeStamp: time);
  for (var i = 0; i < frames; i++) {
    await frame(held: i == 0); // A glide starts a frame after the fingers.
  }
  if (over) return;
  expect(went, greaterThan(_way.reduce((a, b) => a + b) * hard * 0.8), reason: 'it did scroll');
}

Finder _scrollableIn(Finder of) => find.descendant(of: of, matching: find.byType(Scrollable)).first;

/// Every way a swipe goes: even and uneven events, down and back up, swipe after swipe.
Future<void> _swipes(WidgetTester tester, Finder scrollable, {double hard = 1}) async {
  for (final gaps in [_evenly, _unevenly]) {
    await _swipe(tester, scrollable, gaps: gaps, hard: hard);
  }
  for (var i = 0; i < 4; i++) {
    await _swipe(tester, scrollable, frames: 12, hard: hard);
  }
  for (final gaps in [_evenly, _unevenly]) {
    await _swipe(tester, scrollable, gaps: gaps, down: false, hard: hard);
  }
}

void main() {
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.macOS);
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  // Blocks of all heights, so the page's guessed length changes as it scrolls.
  final text = [
    for (var i = 0; i < 160; i++) ...[
      '## Part $i',
      'Words of a paragraph that wraps. ' * (1 + i * 7 % 13),
      if (i % 3 == 0) [for (var k = 0; k < 2 + i % 9; k++) '- [ ] Task $k'].join('\n'),
      if (i % 4 == 1) '| A | B |\n| --- | --- |\n${'| one | two |\n' * (1 + i % 6)}',
      if (i % 5 == 2) '```\n${'code\n' * (3 + i % 11)}```',
    ],
  ].join('\n\n');
  editorTest('a long note', text, platform: TargetPlatform.macOS, (tester, h) async {
    await _swipes(tester, _scrollableIn(find.byType(EditorPage)));
  });

  testWidgets('the sidebar', (tester) async {
    final notes = {for (var i = 100; i < 150; i++) 'Note $i.md': '# Note $i'};
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1100, 900));
    await _swipes(tester, _scrollableIn(find.byKey(const Key('sidebar-list'))));
    await closeApp(tester);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Settings', (tester) async {
    await pumpNoteDuo(
      tester,
      await hostWith({'Ideas.md': '# Ideas'}),
      alphaOpen(),
      size: const Size(1100, 500),
    );
    await press(tester, LogicalKeyboardKey.comma, meta: true);
    await _swipes(tester, _scrollableIn(find.byType(SettingsPageScroll)), hard: 0.2);
    await closeApp(tester);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a menu', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: NoteDuoApp(
          home: Builder(
            builder: (context) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => showMenuOverlay(
                context: context,
                menu: [
                  FItemGroup(
                    children: [for (var i = 0; i < 150; i++) MenuAction(title: 'Item $i', onPress: () {})],
                  ),
                ],
                position: d.globalPosition & Size.zero,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(300, 100));
    await tester.pumpAndSettle();
    await _swipes(tester, _scrollableIn(find.byType(MenuScroll)), hard: 0.4);
    await closeApp(tester);
    debugDefaultTargetPlatformOverride = null;
  });
}

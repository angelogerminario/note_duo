// The trackpad on a board (a canvas, paper, a PDF): let go, it glides on as the platform's lists do
// (internal 1759); a touch stops it; a board in a note leaves scrolling to the note.
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/surface/board_viewport.dart';
import 'package:note_duo/surface/board_wheel.dart';

const _at = Offset(200, 300);

Widget _app(Widget child) => Directionality(
  textDirection: TextDirection.ltr,
  child: ScrollConfiguration(behavior: const AppScrollBehavior().copyWith(scrollbars: false), child: child),
);

Widget _board(BoardViewport v, {bool embedded = false}) => _app(
  BoardWheel(
    viewport: v,
    embedded: embedded,
    child: const ColoredBox(color: Color(0xFFFFFFFF), child: SizedBox.expand()),
  ),
);

/// Two fingers up the trackpad, 12 points each 8 ms, then let go; [scale] at the end of it.
Future<void> _swipe(WidgetTester t, {double scale = 1}) async {
  final g = await t.createGesture(kind: PointerDeviceKind.trackpad);
  var time = Duration.zero;
  await g.panZoomStart(_at, timeStamp: time);
  for (var i = 1; i <= 12; i++) {
    time += const Duration(milliseconds: 8);
    await g.panZoomUpdate(_at, pan: Offset(0, -12.0 * i), scale: 1 + (scale - 1) * i / 12, timeStamp: time);
    await t.pump(const Duration(milliseconds: 8));
  }
  await g.panZoomEnd(timeStamp: time);
}

Future<void> _rest(WidgetTester t) async {
  for (var i = 0; i < 500; i++) {
    await t.pump(const Duration(milliseconds: 8));
  }
}

void main() {
  testWidgets('let go, a board glides as far as a list does', (t) async {
    final list = ScrollController();
    addTearDown(list.dispose);
    await t.pumpWidget(
      _app(SingleChildScrollView(controller: list, child: const SizedBox(height: 90000, width: 800))),
    );
    await _swipe(t);
    final listAt = list.offset;
    await _rest(t);
    final listGlide = list.offset - listAt;
    expect(listGlide, greaterThan(50));

    final v = BoardViewport();
    addTearDown(v.dispose);
    await t.pumpWidget(_board(v));
    await _swipe(t);
    final from = v.offset;
    expect(from.dy, -144);
    await _rest(t);
    expect((from - v.offset).dy, closeTo(listGlide, listGlide * 0.1));
    expect(v.hold(), isFalse, reason: 'it has stopped');
  }, variant: TargetPlatformVariant.all(excluding: {TargetPlatform.fuchsia}));

  testWidgets('fingers back on the trackpad stop it', (t) async {
    final v = BoardViewport();
    addTearDown(v.dispose);
    await t.pumpWidget(_board(v));
    await _swipe(t);
    await t.pump(const Duration(milliseconds: 8));
    await t.pump(const Duration(milliseconds: 50));
    await t.sendEventToBinding(const PointerScrollInertiaCancelEvent(position: _at));
    final held = v.offset;
    await _rest(t);
    expect(v.offset, held);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('a pinch doesn’t throw the board; one in a note stays put', (t) async {
    final v = BoardViewport();
    addTearDown(v.dispose);
    await t.pumpWidget(_board(v));
    await _swipe(t, scale: 1.5);
    expect(v.scale, closeTo(1.5, 1e-6));
    final from = v.offset;
    await _rest(t);
    expect(v.offset, from);

    final inNote = BoardViewport();
    addTearDown(inNote.dispose);
    await t.pumpWidget(_board(inNote, embedded: true));
    await _swipe(t);
    await _rest(t);
    expect(inNote.offset, Offset.zero);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('a mouse’s wheel: with Shift it pans sideways, a notch with Ctrl zooms a little', (t) async {
    final v = BoardViewport();
    addTearDown(v.dispose);
    await t.pumpWidget(_board(v));
    Future<void> notch(LogicalKeyboardKey held) async {
      await t.sendKeyDownEvent(held);
      await t.sendEventToBinding(const PointerScrollEvent(position: _at, scrollDelta: Offset(0, 100)));
      await t.sendKeyUpEvent(held);
      await t.pump();
    }

    await notch(LogicalKeyboardKey.shiftLeft);
    expect(v.offset, const Offset(-100, 0));
    await notch(LogicalKeyboardKey.controlLeft);
    expect(v.scale, inExclusiveRange(0.7, 0.95));
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.linux}));
}

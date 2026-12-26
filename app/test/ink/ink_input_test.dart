// The ink input's routing (CANVAS.md §3): what draws, what pans, what is a palm, on a bare
// `InkInput` with a fake viewport (no Pencil plugin: stylet is null).
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/ink/ink_environment.dart';
import 'package:note_duo/ink/ink_input.dart';
import 'package:note_duo/ink/ink_tool.dart';
import 'package:note_duo/ink/ink_viewport.dart';
import 'package:note_duo/ink/live_ink.dart';

class FakeViewport extends ChangeNotifier implements InkViewport {
  @override
  double scale = 1;
  @override
  Offset offset = Offset.zero;
  final gestures = <(Offset, Offset, double)>[];

  @override
  Offset toWorld(Offset screen) => (screen - offset) / scale;

  @override
  void gesture(Offset from, Offset to, double factor) => gestures.add((from, to, factor));

  final releases = <Offset>[];
  int holds = 0;

  @override
  void release(Offset velocity) => releases.add(velocity);

  @override
  bool hold() {
    holds++;
    return false;
  }
}

class FakeErase implements InkErase {
  final log = <String>[];

  @override
  void begin() => log.add('begin');

  @override
  void at(CanvasPoint point, double radius) => log.add('at ${point.x.round()},${point.y.round()} $radius');

  @override
  void end({required bool commit}) => log.add(commit ? 'end' : 'cancel');
}

class Harness {
  final viewport = FakeViewport();
  final live = LiveInk();
  final environment = InkEnvironment();
  final erase = FakeErase();
  final strokes = <(InkTool, double, Float64List)>[];
  int toggles = 0;

  Future<void> pump(
    WidgetTester tester, {
    CanvasTool tool = CanvasTool.pen,
    InkTool? ink = InkTool.pen,
    InkShape? shape,
    bool enabled = true,
  }) => tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(),
      child: InkInput(
        enabled: enabled,
        tool: tool,
        ink: tool == CanvasTool.eraser ? null : ink,
        shape: shape,
        color: const Color(0xFF000000),
        width: 3,
        viewport: viewport,
        live: live,
        environment: environment,
        onStroke: (tool, width, points) => strokes.add((tool, width, points)),
        onErase: erase,
        onToggleEraser: () => toggles++,
        child: const SizedBox.expand(),
      ),
    ),
  );
}

Duration ms(int n) => Duration(milliseconds: n);

/// A contact that goes down at [from] at [start] ms and moves by [step] every 8 ms, [n] times.
Future<TestGesture> drag(
  WidgetTester tester,
  PointerDeviceKind kind,
  Offset from,
  Offset step, {
  int pointer = 1,
  int start = 0,
  int n = 10,
  bool up = true,
}) async {
  final g = await tester.createGesture(kind: kind, pointer: pointer);
  await g.down(from, timeStamp: ms(start));
  for (var i = 1; i <= n; i++) {
    await g.moveTo(from + step * i.toDouble(), timeStamp: ms(start + 8 * i));
  }
  if (up) await g.up(timeStamp: ms(start + 8 * n + 8));
  return g;
}

void main() {
  testWidgets('a mouse drag draws a stroke in canvas points', (tester) async {
    final h = Harness()
      ..viewport.scale = 2
      ..viewport.offset = const Offset(10, 10);
    await h.pump(tester);
    await drag(tester, PointerDeviceKind.mouse, const Offset(10, 10), const Offset(10, 0));
    expect(h.strokes, hasLength(1));
    final (tool, width, p) = h.strokes.single;
    expect((tool, width), (InkTool.pen, 3.0));
    expect((p[0], p[1]), (0.0, 0.0));
    expect((p[p.length - 3], p[p.length - 2]), (50.0, 0.0));
    expect(h.live.active, isFalse);
  });

  testWidgets('a finger draws until a Pencil is used; then it pans past the gates', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await drag(tester, PointerDeviceKind.touch, const Offset(100, 100), const Offset(5, 0));
    expect(h.strokes, hasLength(1));

    await drag(tester, PointerDeviceKind.stylus, const Offset(100, 200), const Offset(5, 0), pointer: 2);
    expect(h.strokes, hasLength(2));
    expect(h.environment.pencilUsed.value, isTrue);

    // Long after the Pencil: a finger is pending until it has moved 12 points and is 100 ms old.
    final g = await drag(
      tester,
      PointerDeviceKind.touch,
      const Offset(100, 300),
      const Offset(4, 0),
      pointer: 3,
      start: 2000,
      n: 20,
      up: false,
    );
    expect(h.strokes, hasLength(2));
    expect(h.viewport.gestures, isNotEmpty);
    final first = h.viewport.gestures.first;
    // It starts from where it is: the 100 ms it waited are not applied.
    expect(first.$1.dx, greaterThanOrEqualTo(100 + 4.0 * 12));
    await g.up(timeStamp: ms(3000));
  });

  testWidgets('touches near the Pencil are palms; so is a wide one', (tester) async {
    final h = Harness()..environment.pencilUsed.value = true;
    await h.pump(tester);
    // A hand rests, then the Pencil lands: the hand never pans, even when it moves.
    final hand = await tester.createGesture(kind: PointerDeviceKind.touch, pointer: 1);
    await hand.down(const Offset(300, 300), timeStamp: ms(0));
    final pencil = await drag(
      tester,
      PointerDeviceKind.stylus,
      const Offset(100, 100),
      const Offset(5, 0),
      pointer: 2,
      start: 50,
      up: false,
    );
    for (var i = 1; i <= 30; i++) {
      await hand.moveTo(Offset(300 + 3.0 * i, 300), timeStamp: ms(150 + 8 * i));
    }
    await pencil.up(timeStamp: ms(400));
    expect(h.viewport.gestures, isEmpty);
    expect(h.strokes, hasLength(1));
    await hand.up(timeStamp: ms(500));

    // Less than half a second after the Pencil lifts: a palm.
    await drag(
      tester,
      PointerDeviceKind.touch,
      const Offset(300, 300),
      const Offset(5, 0),
      pointer: 3,
      start: 600,
      n: 30,
    );
    expect(h.viewport.gestures, isEmpty);

    // A touch 40 points wide, long after: a palm.
    tester.binding.handlePointerEvent(
      const PointerDownEvent(
        pointer: 4,
        position: Offset(300, 300),
        radiusMajor: 40,
        timeStamp: Duration(seconds: 5),
      ),
    );
    for (var i = 1; i <= 30; i++) {
      tester.binding.handlePointerEvent(
        PointerMoveEvent(
          pointer: 4,
          position: Offset(300 + 3.0 * i, 300),
          radiusMajor: 40,
          timeStamp: Duration(seconds: 5, milliseconds: 8 * i),
        ),
      );
    }
    tester.binding.handlePointerEvent(const PointerUpEvent(pointer: 4, timeStamp: Duration(seconds: 6)));
    expect(h.viewport.gestures, isEmpty);
  });

  testWidgets('a second finger turns a finger stroke into a pinch', (tester) async {
    final h = Harness();
    await h.pump(tester);
    final a = await drag(
      tester,
      PointerDeviceKind.touch,
      const Offset(100, 100),
      const Offset(2, 0),
      n: 3,
      up: false,
    );
    expect(h.live.active, isTrue);
    final b = await tester.createGesture(kind: PointerDeviceKind.touch, pointer: 2);
    await b.down(const Offset(200, 100), timeStamp: ms(40));
    expect(h.live.active, isFalse);
    await b.moveTo(const Offset(250, 100), timeStamp: ms(60));
    await a.up(timeStamp: ms(80));
    await b.up(timeStamp: ms(80));
    expect(h.strokes, isEmpty);
    expect(h.viewport.gestures.single.$3, greaterThan(1)); // the fingers spread: zoom in
  });

  testWidgets('two fingers scrolling hand the view their speed as they lift; a touch holds it', (
    tester,
  ) async {
    final h = Harness();
    await h.pump(tester);
    final a = await tester.createGesture(kind: PointerDeviceKind.touch, pointer: 1);
    final b = await tester.createGesture(kind: PointerDeviceKind.touch, pointer: 2);
    await a.down(const Offset(100, 400), timeStamp: ms(0));
    await b.down(const Offset(200, 400), timeStamp: ms(4));
    expect(h.viewport.holds, 1, reason: 'the first touch stops a glide');
    for (var i = 1; i <= 8; i++) {
      await a.moveTo(Offset(100, 400 - 20.0 * i), timeStamp: ms(8 * i));
      await b.moveTo(Offset(200, 400 - 20.0 * i), timeStamp: ms(8 * i + 1));
    }
    await a.up(timeStamp: ms(70));
    expect(h.viewport.releases, isEmpty, reason: 'a finger is still down');
    await b.up(timeStamp: ms(72));
    expect(h.viewport.releases.single.dy, lessThan(-1000), reason: 'moving up fast');
    expect(h.strokes, isEmpty);
  });

  testWidgets('the eraser: begin, a canvas point and radius per sample, end', (tester) async {
    final h = Harness()..viewport.scale = 2;
    await h.pump(tester, tool: CanvasTool.eraser);
    await drag(tester, PointerDeviceKind.mouse, const Offset(20, 20), const Offset(20, 0), n: 2);
    expect(h.erase.log, ['begin', 'at 10,10 6.0', 'at 20,10 6.0', 'at 30,10 6.0', 'at 30,10 6.0', 'end']);
    expect(h.strokes, isEmpty);
    expect(h.live.eraser, isNull);
  });

  testWidgets('off, it does nothing; picking another tool cancels a stroke', (tester) async {
    final h = Harness();
    await h.pump(tester, enabled: false);
    await drag(tester, PointerDeviceKind.mouse, const Offset(20, 20), const Offset(20, 0));
    expect(h.strokes, isEmpty);

    await h.pump(tester);
    final g = await drag(
      tester,
      PointerDeviceKind.mouse,
      const Offset(20, 20),
      const Offset(20, 0),
      up: false,
    );
    await h.pump(tester, tool: CanvasTool.marker);
    await g.up(timeStamp: ms(500));
    expect(h.strokes, isEmpty);
    expect(h.live.active, isFalse);
  });

  testWidgets('Shapes drags a shape out: its points exactly, the tool its own', (tester) async {
    final h = Harness();
    await h.pump(tester, tool: CanvasTool.shapes, ink: InkTool.fineliner, shape: InkShape.rectangle);
    await drag(tester, PointerDeviceKind.mouse, const Offset(10, 10), const Offset(10, 5));
    final (tool, _, p) = h.strokes.single;
    expect(tool, InkTool.fineliner);
    expect(p, shapePoints(InkShape.rectangle, const CanvasPoint(10, 10), const CanvasPoint(110, 60)));
  });

  testWidgets('a stroke held still becomes a straight line whose end follows', (tester) async {
    final h = Harness();
    await h.pump(tester);
    final g = await tester.createGesture(kind: PointerDeviceKind.touch);
    await g.down(const Offset(100, 100), timeStamp: ms(0));
    for (var i = 1; i <= 10; i++) {
      await g.moveTo(Offset(100 + 6.0 * i, 100 + (i.isOdd ? 3 : -3)), timeStamp: ms(8 * i));
    }
    // A jitter within the slop does not restart the hold.
    await tester.pump(ms(300));
    await g.moveTo(const Offset(161, 98), timeStamp: ms(400));
    await tester.pump(ms(250));
    expect(h.live.points.length, 2, reason: 'straight from its start');
    await g.moveTo(const Offset(200, 150), timeStamp: ms(700));
    await g.up(timeStamp: ms(720));
    final p = h.strokes.single.$3;
    expect([p[0], p[1], p[3], p[4]], [100, 100, 200, 150]);
  });

  testWidgets('a short stroke or a shape held still stays as it is', (tester) async {
    final h = Harness();
    await h.pump(tester);
    final g = await drag(
      tester,
      PointerDeviceKind.touch,
      const Offset(100, 100),
      const Offset(2, 1),
      up: false,
    );
    await tester.pump(ms(600));
    expect(h.live.points.length, greaterThan(2), reason: 'not far enough to be a line');
    await g.up(timeStamp: ms(700));

    await h.pump(tester, tool: CanvasTool.shapes, ink: InkTool.fineliner, shape: InkShape.ellipse);
    final s = await drag(
      tester,
      PointerDeviceKind.touch,
      const Offset(100, 100),
      const Offset(8, 8),
      pointer: 2,
      up: false,
    );
    await tester.pump(ms(600));
    await s.up(timeStamp: ms(700));
    expect(h.strokes.last.$3.length ~/ 3, greaterThan(24));
  });
}

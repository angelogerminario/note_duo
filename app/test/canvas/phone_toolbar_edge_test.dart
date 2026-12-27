// The drawing toolbar's place on a phone (internal 1976): a canvas's, a paper canvas's and a PDF's bar
// goes to any edge by a drag or Toolbar Position in ⋯, on a small phone and on the folded Duo; every
// button can be reached there, clear of the page's top and the camera's strip; the edge is kept on
// this device, apart from a wide window's.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/board/canvas_board.dart';
import 'package:note_duo/platform/vertical_bar.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/surface/toolbar_edge.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../layout_rules.dart';
import '../pdf/pdf_view_test.dart' show openPdf;
import '../shell/sidebar_corner_test.dart' show safeArea;
import '../shell/support.dart';

/// The folded Duo's camera at the right.
final class _Camera implements VerticalBar {
  @override
  Future<void> allow(bool allowed) async {}
  @override
  Stream<CameraPlace> camera() =>
      Stream.value(const CameraPlace(CameraEdge.trailing, EdgeInsets.fromLTRB(2, 26, _strip, 608)));
}

const _strip = 84.0;

typedef _Device = ({String name, Size size, EdgeInsets safe, bool camera, ToolbarEdge own});

const List<_Device> _devices = [
  (
    name: 'a small phone',
    size: Size(375, 667),
    safe: EdgeInsets.only(top: 20),
    camera: false,
    own: ToolbarEdge.bottom,
  ),
  (
    name: 'the folded Duo',
    size: Size(461, 678),
    safe: EdgeInsets.only(right: _strip, bottom: 34),
    camera: true,
    own: ToolbarEdge.right,
  ),
];

const _canvasButtons = [
  'canvas-tool-select',
  'canvas-tool-lasso',
  'canvas-tool-pen',
  'canvas-tool-marker',
  'canvas-tool-shapes',
  'canvas-tool-eraser',
  'canvas-add-menu',
  'canvas-undo',
  'canvas-redo',
];

const _pdfButtons = [
  'pdf-tool-select',
  'pdf-tool-lasso',
  'pdf-tool-pen',
  'pdf-tool-marker',
  'pdf-tool-shapes',
  'pdf-tool-eraser',
  'pdf-undo',
  'pdf-redo',
  'pdf-done',
];

Finder _key(String key) => find.byKey(Key(key));

final _canvas = _key('canvas-toolbar'), _pdf = _key('pdf-toolbar');

Future<void> _open(
  WidgetTester tester,
  _Device device, {
  bool paper = false,
  MemoryPreferencesStore? preferences,
}) async {
  final doc = CanvasDoc(
    nodes: [
      CanvasNode(id: 'a', content: TextContent('A'), frame: const CanvasRect(0, 0, 200, 80)),
      CanvasNode(id: 'b', content: TextContent('B'), frame: const CanvasRect(3000, 3000, 200, 80)),
    ],
    paper: paper ? CanvasPaper(id: 'p', style: PaperStyle.lined) : null,
  );
  await pumpNoteDuo(
    tester,
    await hostWith({'Board.canvas': doc.encode()}),
    alphaOpen(),
    size: device.size,
    preferences: preferences,
    overrides: [if (device.camera) verticalBarProvider.overrideWithValue(_Camera())],
  );
  await safeArea(tester, device.safe);
  tabsOf(tester).open(CanvasDestination(VaultPath('Board.canvas')));
  await tester.pumpAndSettle();
}

Future<void> _openPdf(WidgetTester tester, _Device device, {MemoryPreferencesStore? preferences}) async {
  await openPdf(
    tester,
    size: device.size,
    preferences: preferences,
    overrides: [if (device.camera) verticalBarProvider.overrideWithValue(_Camera())],
  );
  await safeArea(tester, device.safe);
  await tester.tap(_key('pdf-write'));
  await tester.pumpAndSettle();
}

/// Toolbar Position in ⋯.
Future<void> _pick(WidgetTester tester, ToolbarEdge edge, {bool canvas = true}) async {
  for (final key in [
    'phone-more',
    if (canvas) 'canvas-settings',
    'canvas-toolbar-position',
    'canvas-toolbar-${edge.name}',
  ]) {
    await tester.ensureVisible(_key(key));
    await tester.tap(_key(key));
    await tester.pumpAndSettle();
  }
}

/// Drags the bar by [button] to [to].
Future<void> _drag(WidgetTester tester, String button, Offset to) async {
  final from = tester.getCenter(_key(button));
  final finger = await tester.startGesture(from);
  for (var i = 1; i <= 20; i++) {
    await finger.moveTo(Offset.lerp(from, to, i / 20)!);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await finger.up();
  await tester.pumpAndSettle();
}

/// The middle of [edge] of the screen, a finger's width in.
Offset _by(ToolbarEdge edge, Size size) => switch (edge) {
  ToolbarEdge.bottom => Offset(size.width / 2, size.height - 30),
  ToolbarEdge.top => Offset(size.width / 2, 60),
  ToolbarEdge.left => Offset(20, size.height / 2),
  ToolbarEdge.right => Offset(size.width - 20, size.height / 2),
};

void _expectOn(WidgetTester tester, ToolbarEdge edge, Finder bar, _Device device) {
  final r = tester.getRect(bar), screen = screenOf(tester);
  expectOnScreen(tester, bar);
  expectClear(tester, bar, _key('phone-buttons'), reason: '$edge: clear of ‹ and ⋯');
  expect(r.width > r.height, edge.axis == Axis.horizontal, reason: '$edge: across or upright');
  final near = switch (edge) {
    ToolbarEdge.bottom => screen.height - r.bottom,
    ToolbarEdge.top => r.top - tester.getRect(_key('phone-buttons')).bottom,
    ToolbarEdge.left => r.left,
    ToolbarEdge.right => screen.width - r.right,
  };
  expect(near, inInclusiveRange(0, 40), reason: '$edge: by it');
  if (device.camera && (edge == ToolbarEdge.top || edge == ToolbarEdge.left)) {
    expect(r.right, lessThanOrEqualTo(screen.width - _strip), reason: '$edge: clear of the status column');
  }
}

void _expectReached(WidgetTester tester, List<String> buttons, ToolbarEdge edge) {
  for (final button in buttons) {
    expectOnScreen(tester, _key(button), reason: '$edge: $button');
    expect(_key(button).hitTestable(), findsOneWidget, reason: '$edge: $button');
  }
}

String? _kept(MemoryPreferencesStore store) => store.saved?['canvas.phoneToolbarEdge'] as String?;

void main() {
  for (final device in _devices) {
    group(device.name, () {
      for (final paper in [false, true]) {
        testWidgets('Toolbar Position puts ${paper ? 'a paper canvas’s' : 'a canvas’s'} bar on each edge', (
          tester,
        ) async {
          await _open(tester, device, paper: paper);
          _expectOn(tester, device.own, _canvas, device);
          for (final edge in [ToolbarEdge.left, ToolbarEdge.top, ToolbarEdge.right, ToolbarEdge.bottom]) {
            await _pick(tester, edge);
            _expectOn(tester, edge, _canvas, device);
            _expectReached(tester, _canvasButtons, edge);
            if (!paper) {
              expectOnScreen(tester, _key('board-whole'));
              expectClear(tester, _canvas, _key('board-whole'), reason: '$edge: the map beside the bar');
            }
            await tester.tap(_key('canvas-tool-pen'));
            await tester.pumpAndSettle();
            await tester.tap(_key('canvas-tool-pen'));
            await tester.pumpAndSettle();
            final panel = _key('canvas-ink-panel');
            expectOnScreen(tester, panel, reason: '$edge: the pen’s panel');
            expectClear(tester, panel, _canvas);
            expectClear(tester, panel, _key('phone-buttons'));
            await tester.tap(_key('canvas-tool-select'));
            await tester.pumpAndSettle();
          }
          await closeApp(tester);
        });
      }

      testWidgets('a canvas’s bar is dragged to each edge and kept there', (tester) async {
        final store = MemoryPreferencesStore();
        await _open(tester, device, preferences: store);
        for (final edge in [ToolbarEdge.left, ToolbarEdge.top, ToolbarEdge.right, ToolbarEdge.bottom]) {
          await _drag(tester, 'canvas-tool-pen', _by(edge, device.size));
          _expectOn(tester, edge, _canvas, device);
          expect(_kept(store), edge == device.own && device.camera ? isNull : edge.name);
        }
        expect(store.saved?['canvas.toolbarEdge'], isNull, reason: 'a wide window’s is its own');
        await closeApp(tester);
      });

      testWidgets('a PDF’s tools: Toolbar Position, a drag, every button in reach', (tester) async {
        final store = MemoryPreferencesStore();
        await _openPdf(tester, device, preferences: store);
        _expectOn(tester, device.own, _pdf, device);
        for (final edge in [ToolbarEdge.left, ToolbarEdge.top, ToolbarEdge.right, ToolbarEdge.bottom]) {
          await _pick(tester, edge, canvas: false);
          _expectOn(tester, edge, _pdf, device);
          _expectReached(tester, _pdfButtons, edge);
          await tester.tap(_key('pdf-tool-pen'));
          await tester.pumpAndSettle();
          if (_key('canvas-ink-panel').evaluate().isEmpty) {
            await tester.tap(_key('pdf-tool-pen'));
            await tester.pumpAndSettle();
          }
          expectOnScreen(tester, _key('canvas-ink-panel'), reason: '$edge: the pen’s panel');
          expectClear(tester, _key('canvas-ink-panel'), _pdf);
          await tester.tap(_key('pdf-tool-select'));
          await tester.pumpAndSettle();
        }
        await _drag(tester, 'pdf-tool-pen', _by(ToolbarEdge.left, device.size));
        _expectOn(tester, ToolbarEdge.left, _pdf, device);
        expect(_kept(store), 'left');
        await closeApp(tester);
      });
    });
  }

  testWidgets('the edge is there again after the app is opened anew, for a PDF too', (tester) async {
    final store = MemoryPreferencesStore();
    await _open(tester, _devices.last, preferences: store);
    await _pick(tester, ToolbarEdge.bottom);
    await closeApp(tester);
    await _open(tester, _devices.last, preferences: store);
    _expectOn(tester, ToolbarEdge.bottom, _canvas, _devices.last);
    expectAtBottom(tester, _canvas, inset: 34);
    await closeApp(tester);
    await _openPdf(tester, _devices.last, preferences: store);
    _expectOn(tester, ToolbarEdge.bottom, _pdf, _devices.last);
    await closeApp(tester);
  });

  testWidgets('unfolded, the Duo keeps its wide window’s edge; folded again, the phone’s', (tester) async {
    final duo = _devices.last;
    await _open(tester, duo, preferences: MemoryPreferencesStore({'canvas.toolbarEdge': 'top'}));
    _expectOn(tester, ToolbarEdge.right, _canvas, duo);
    await _pick(tester, ToolbarEdge.left);
    Future<void> window(Size size) async {
      tester.view.physicalSize = size * tester.view.devicePixelRatio;
      await tester.pumpAndSettle();
    }

    await window(const Size(951, 669));
    final bar = tester.getRect(_canvas), board = tester.getRect(find.byType(CanvasBoard));
    expect(bar.width, greaterThan(bar.height));
    expect(bar.center.dy, lessThan(board.center.dy), reason: 'at the top');
    await window(duo.size);
    _expectOn(tester, ToolbarEdge.left, _canvas, duo);
    await closeApp(tester);
  });

  testWidgets('a finger slipping on an end button leaves the bar where it is', (tester) async {
    final store = MemoryPreferencesStore();
    await _open(tester, _devices.first, preferences: store);
    final before = tester.getRect(_canvas);
    await _drag(
      tester,
      'canvas-tool-select',
      tester.getCenter(_key('canvas-tool-select')) + const Offset(-15, -35),
    );
    expect(tester.getRect(_canvas), rectMoreOrLessEquals(before, epsilon: 0.5));
    expect(_kept(store), isNull);
    await closeApp(tester);
  });

  testWidgets('a paper page can be moved clear of a bar at the top', (tester) async {
    await _open(tester, _devices.first, paper: true);
    await _pick(tester, ToolbarEdge.top);
    final board = tester.state<CanvasBoardState>(find.byType(CanvasBoard));
    final page = board.document.doc!.paper!.page(0);
    board.viewport.set(board.viewport.scale, const Offset(0, 5000));
    await tester.pumpAndSettle();
    final top = tester.getTopLeft(find.byType(CanvasBoard)) + board.viewport.toScreen(Offset(0, page.top));
    expect(top.dy, greaterThanOrEqualTo(tester.getRect(_canvas).bottom));
    await closeApp(tester);
  });
}

// A phone's top band on every screen (internal 1091–1096):
// Home's vault row, To-do's and Calendar's headers and a note's ‹ ⋯ in one band as tall as the
// status bar's row, right under it, or in it beside the clock with the camera in a corner (the
// folded Duo); a note's status bar stands beside the camera (the Duo's column) and its band
// starts at the top; Home's ⋯ holds Settings and Commands. Mock files.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/features/todo/todo_side.dart';
import 'package:note_duo/platform/vertical_bar.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart' show VaultPath;

import '../layout_rules.dart';
import 'sidebar_corner_test.dart' show safeArea;
import 'support.dart';

const _screen = Size(461, 1000); // the folded Duo
const _row = 82.0; // the folded Duo's status bar row with the camera
const _camera = 84.0; // the corner's, the camera's
const _line = 48.0; // the camera's line

/// A fake of iOS's: [move] tells a new place, as a Live Activity does.
final class _Bar implements VerticalBar {
  _Bar(CameraEdge edge) : _place = edge == CameraEdge.none ? CameraPlace.none : CameraPlace(edge, _where);
  static const _where = EdgeInsets.fromLTRB(2, 26, _camera, 1000 - 70);
  CameraPlace _place;
  final _moves = StreamController<CameraPlace>.broadcast(sync: true);
  final asked = <bool>[];
  void move(EdgeInsets bar) => _moves.add(_place = CameraPlace(_place.edge, bar));
  @override
  Future<void> allow(bool allowed) async => asked.add(allowed);
  @override
  Stream<CameraPlace> camera() => Stream.multi((to) {
    to.add(_place);
    _moves.stream.listen(to.add);
  });
}

Finder _key(String key) => find.byKey(Key(key));

Future<_Bar> _pump(WidgetTester tester, {CameraEdge camera = CameraEdge.none}) async {
  final bar = _Bar(camera);
  await pumpNoteDuo(
    tester,
    await hostWith({'Plan.md': '# Plan\n\nThe plan.', 'Board.canvas': '{"nodes":[],"edges":[]}'}),
    alphaOpen(),
    size: _screen,
    preferences: MemoryPreferencesStore({'screen': 'notes'}),
    overrides: [verticalBarProvider.overrideWithValue(bar)],
  );
  await safeArea(tester, const EdgeInsets.only(top: _row, bottom: 34));
  await tester.pumpAndSettle();
  return bar;
}

void main() {
  testWidgets('Home, To-do and Calendar: one band under the status bar, as tall on each', (tester) async {
    await _pump(tester);
    final vault = tester.getRect(_key('vault-row'));
    expect(vault.top, moreOrLessEquals(_row));
    expect(vault.height, moreOrLessEquals(TopBand.height));
    for (final s in ['todo', 'calendar']) {
      await tester.tap(_key('nav-$s'));
      await tester.pumpAndSettle();
      final band = tester.getRect(_key('screen-band'));
      expect(band.top, moreOrLessEquals(_row), reason: s);
      expect(band.height, moreOrLessEquals(TopBand.height), reason: s);
    }
    await closeApp(tester);
  });

  testWidgets('a note: ‹ and ⋯ right under the status bar; beside the camera it starts at the top', (
    tester,
  ) async {
    final bar = await _pump(tester);
    tabsOf(tester).open(note('Plan.md'));
    await tester.pumpAndSettle();
    expect(bar.asked, [true], reason: 'a note’s status bar stands beside the camera');
    for (final k in ['tab-back', 'phone-more']) {
      final r = tester.getRect(_key(k));
      expectHittable(tester, _key(k));
      expect(r.top, inInclusiveRange(_row, _row + 20), reason: '$k right under the status bar');
    }
    // The Duo's column: no top inset, the status bar on the right.
    await safeArea(tester, const EdgeInsets.only(right: 84, bottom: 34));
    await tester.pumpAndSettle();
    final more = tester.getRect(_key('phone-more'));
    expect(more.bottom, lessThan(_row), reason: 'at the top, in the row’s place');
    expect(more.right, lessThanOrEqualTo(_screen.width - 84), reason: 'clear of the column');

    tabsOf(tester).goHome();
    await tester.pumpAndSettle();
    expect(bar.asked, [true, false], reason: 'Home’s status bar is the row again');
    await closeApp(tester);
  });

  testWidgets('with room (the unfolded Duo) the status bar stays beside the camera on every screen', (
    tester,
  ) async {
    final bar = await _pump(tester);
    expect(bar.asked, isEmpty, reason: 'folded, Home: the row');
    // Unfolded: the wide layout, no band of its own to fill the row (internal 1103).
    tester.view.physicalSize = const Size(951, 669) * tester.view.devicePixelRatio;
    await tester.pumpAndSettle();
    expect(bar.asked, [true], reason: 'beside the camera');
    for (final s in ['todo', 'calendar', 'notes']) {
      await tester.tap(_key('nav-$s').hitTestable().first);
      await tester.pumpAndSettle();
      expect(bar.asked, [true], reason: s);
    }
    tester.view.physicalSize = _screen * tester.view.devicePixelRatio;
    await tester.pumpAndSettle();
    expect(bar.asked, [true, false], reason: 'folded again, Home: the row');
    await closeApp(tester);
  });

  testWidgets('the unfolded Duo upright, its icons hidden: Home’s row beside the camera, clear of it', (
    tester,
  ) async {
    final bar = await _pump(tester, camera: CameraEdge.trailing);
    const upright = Size(669, 951);
    bar.move(EdgeInsets.fromLTRB(2, 26, _camera, upright.height - 70));
    tester.view.physicalSize = upright * tester.view.devicePixelRatio;
    await tester.pumpAndSettle();
    expectHittable(tester, _key('open-settings'));
    final gear = tester.getRect(_key('open-settings'));
    expect(gear.bottom, lessThanOrEqualTo(_row), reason: 'in the icons’ row');
    expect(gear.right, lessThanOrEqualTo(upright.width - _camera));
    await closeApp(tester);
  });

  testWidgets('Home’s gear opens Settings; no ⋯, no Commands on a phone (internal 1184)', (tester) async {
    await _pump(tester);
    expect(_key('open-commands'), findsNothing);
    expect(_key('home-more'), findsNothing);
    await tester.tap(_key('open-settings'));
    await tester.pumpAndSettle();
    expect(_key('settings-root'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets(
    'another vault opened: the unfolded Duo\'s icons stay beside the camera, the folded one\'s row',
    (tester) async {
      for (final (size, vertical) in [(const Size(1000, 760), true), (_screen, false)]) {
        final bar = _Bar(CameraEdge.none);
        await pumpNoteDuo(
          tester,
          FakeVaultHost(),
          MemoryVaultRegistryStore(const VaultList([vaultA, vaultB], 'a')),
          size: size,
          overrides: [verticalBarProvider.overrideWithValue(bar)],
        );
        final vaults = containerOf(tester);
        final shown = [if (vertical) true];
        expect(bar.asked, shown);
        unawaited(vaults.read(openVaultProvider.notifier).open(vaultB));
        await tester.pumpAndSettle();
        expect(vaults.read(openVaultProvider).value!.record.id, vaultB.id);
        expect(bar.asked, shown, reason: 'never the other way, not even for a moment');
        await closeApp(tester);
      }
    },
  );

  testWidgets('a page opened slides in over Home; back, it slides away', (tester) async {
    await _pump(tester);
    tabsOf(tester).open(note('Plan.md'));
    await tester.pump();
    await tester.pump(PagePush.duration * 0.3);
    expect(_key('home-page'), findsOneWidget, reason: 'Home under the note while it comes');
    final more = tester.getRect(_key('phone-more'));
    expect(more.left, greaterThan(_screen.width - 80), reason: 'the note’s buttons come with it');
    await tester.pumpAndSettle();
    expect(_key('home-page'), findsNothing);

    tabsOf(tester).goHome();
    await tester.pump();
    await tester.pump(PagePush.duration * 0.3);
    expect(_key('phone-more'), findsOneWidget, reason: 'the note on its way out');
    await tester.pumpAndSettle();
    expect(_key('phone-more'), findsNothing);
    await closeApp(tester);
  });

  group('the camera in a corner (the folded Duo): the bars in its row', () {
    testWidgets('Home, To-do and Calendar: on the camera\'s line, short of it', (tester) async {
      await _pump(tester, camera: CameraEdge.trailing);
      final clear = _screen.width - _camera;
      final vault = tester.getRect(_key('vault-row'));
      expect(vault.center.dy, moreOrLessEquals(_line), reason: 'Home: the vault on the camera\'s line');
      expect(vault.right, lessThanOrEqualTo(clear), reason: 'Home: short of the camera');
      for (final k in ['open-settings']) {
        final r = tester.getRect(_key(k));
        expect(r.size, const Size.square(TopBand.rowButton), reason: k);
        expect(r.right, lessThanOrEqualTo(clear), reason: k);
      }
      for (final s in ['todo', 'calendar']) {
        await tester.tap(_key('nav-$s'));
        await tester.pumpAndSettle();
        final band = tester.getRect(_key('screen-band'));
        expect(band.center.dy, moreOrLessEquals(_line), reason: s);
        expect(band.right, lessThanOrEqualTo(clear), reason: s);
      }
      await closeApp(tester);
    });

    testWidgets('the drawer: its vault on the camera\'s line, short of it; elsewhere under the row', (
      tester,
    ) async {
      for (final camera in [CameraEdge.trailing, CameraEdge.none]) {
        await _pump(tester, camera: camera);
        await tester.tap(_key('nav-todo'));
        await tester.pumpAndSettle();
        await tester.tap(_key('toggle-sidebar'));
        await tester.pumpAndSettle();
        final vault = tester.getRect(find.descendant(of: _key('sidebar'), matching: _key('vault-row')));
        final lists = tester.getRect(find.byType(TodoSide));
        if (camera == CameraEdge.trailing) {
          expect(vault.center.dy, moreOrLessEquals(_line), reason: 'on the camera\'s line');
          expect(vault.right, lessThanOrEqualTo(_screen.width - _camera), reason: 'short of it');
          expect(lists.top, lessThan(_row + 30), reason: 'the lists right under the row');
        } else {
          expect(vault.top, greaterThanOrEqualTo(_row), reason: 'under the status bar\'s row');
        }
        await closeApp(tester);
      }
    });

    testWidgets('a canvas: ‹ and ⋯ at the top like a note; its toolbar a rail up the column, at its foot', (
      tester,
    ) async {
      final status = await _pump(tester, camera: CameraEdge.trailing);
      tabsOf(tester).open(CanvasDestination(VaultPath('Board.canvas')));
      await tester.pumpAndSettle();
      expect(status.asked.last, isTrue, reason: 'the status bar beside the camera, as on a note');
      await safeArea(tester, const EdgeInsets.only(right: 84, bottom: 34));
      await tester.pumpAndSettle();
      final more = tester.getRect(_key('phone-more'));
      expect(more.right, lessThanOrEqualTo(_screen.width - 84), reason: 'clear of the column');
      final bar = _key('canvas-toolbar'), rail = tester.getRect(bar);
      expect(rail.height, greaterThan(rail.width), reason: 'upright');
      expect(rail.center.dx, moreOrLessEquals(_screen.width - 42), reason: 'in the column');
      expect(rail.bottom, greaterThan(_screen.height / 2), reason: 'at its foot');
      expectOnScreen(tester, bar);
      expectClear(tester, bar, _key('phone-buttons'));
      expect(
        tester.getCenter(_key('canvas-redo')).dy,
        greaterThan(tester.getCenter(_key('canvas-tool-select')).dy),
        reason: 'the tools down to undo and redo',
      );
      await closeApp(tester);
    });

    testWidgets('a note: the status bar beside the camera, ‹ and ⋯ at the top as before', (tester) async {
      await _pump(tester, camera: CameraEdge.trailing);
      tabsOf(tester).open(note('Plan.md'));
      await tester.pumpAndSettle();
      // iOS stands the status bar in the column: no top inset, the column on the right.
      await safeArea(tester, const EdgeInsets.only(right: 84, bottom: 34));
      await tester.pumpAndSettle();
      final more = tester.getRect(_key('phone-more'));
      expectHittable(tester, _key('phone-more'));
      expect(more.center.dy, moreOrLessEquals(_line));
      expect(more.right, lessThanOrEqualTo(_screen.width - 84));
      await closeApp(tester);
    });
  });
}

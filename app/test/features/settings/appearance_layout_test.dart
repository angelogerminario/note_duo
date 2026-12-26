// Settings › Appearance laid out for a phone and for a window: what is in view at once, the
// phone's shelf of themes, This Device behind a row there. Mock files in memory.
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/services/services.dart';
import 'package:theme_files/theme_files.dart';

import '../../appearance/themes_support.dart';
import '../../layout_rules.dart';
import '../../shell/support.dart';

const _phone = Size(393, 852), _small = Size(320, 640), _wide = Size(1200, 860);

/// Every theme of the app's.
final _themes = ['default', for (final b in builtinThemes.skip(1)) 'builtin:${b.id}'];

/// Adds [count] made-up themes to the vault.
Future<void> _add(WidgetTester tester, int count) async {
  final themes = ProviderScope.containerOf(themesPage(tester)).read(vaultThemesProvider.notifier);
  for (var i = 0; i < count; i++) {
    final name = i == 0 ? 'A made-up theme with a very long name' : 'Made up $i';
    await themes.add(ThemeDoc(name: name, light: {'primary': 0xFF336600 + i}));
  }
  await tester.pumpAndSettle();
}

Future<void> _use(WidgetTester tester, String id) async {
  containerOf(tester).read(appearanceProvider.notifier).change((o) => o.themed(id));
  await tester.pumpAndSettle();
}

/// This device's rows; the switch's is hit by its words.
final _device = [key('theme-size'), key('theme-scale'), find.widgetWithText(FTile, 'Haptic Feedback')];

void main() {
  testWidgets('a phone: the mode, every theme and the accent are in view without scrolling', (tester) async {
    await openThemes(tester, size: _phone);
    // The modes are a bar's tabs: each as tall as the bar.
    final modes = find.ancestor(of: key('theme-mode-0'), matching: find.byType(FTabs));
    expectOnScreen(tester, modes);
    expectHittable(tester, modes);
    for (final id in ['theme-add', 'theme-more', for (final id in _themes) 'theme-card-$id']) {
      expectOnScreen(tester, key(id), reason: id);
      expectHittable(tester, key(id));
    }
    // All the colours stand on one line, so a dot's room is as tall as a finger needs, not as wide.
    // Rose is offered only to who has it.
    for (var i = 0; i < AccentColor.values.length - 1; i++) {
      final dot = key('theme-accent-$i');
      expectOnScreen(tester, dot, reason: 'dot $i');
      expect(tester.getSize(dot).height, greaterThanOrEqualTo(44));
    }
    await closeApp(tester);
  });

  testWidgets('a phone: what a finger hits is big enough', (tester) async {
    await openThemes(tester, size: _phone);
    for (final id in [
      for (final id in _themes) 'theme-card-$id',
      'theme-add',
      'theme-more',
      'theme-colors',
      'theme-text',
      'theme-contrast',
      'theme-roundness',
      'theme-device',
      'theme-reset',
    ]) {
      final size = tester.getSize(key(id));
      expect(size.shortestSide, greaterThanOrEqualTo(44), reason: '$id: $size');
    }
    await closeApp(tester);
  });

  for (final size in [_phone, _small]) {
    testWidgets('$size: with many themes the shelf shows the one in use, and scrolls to the rest', (
      tester,
    ) async {
      await openThemes(tester, size: size);
      await _add(tester, 20);
      final shelf = tester.getSize(key('theme-shelf')).height;
      for (final id in ['vault:made-up-19', 'default', 'vault:made-up-5']) {
        await _use(tester, id);
        expectOnScreen(tester, key('theme-card-$id'), reason: id);
        expectHittable(tester, key('theme-card-$id'));
      }
      expect(tester.getSize(key('theme-shelf')).height, shelf, reason: 'more themes, no longer page');
      await tapKey(tester, 'theme-card-builtin:${builtinThemes.last.id}');
      expect(key('theme-in-use-builtin:${builtinThemes.last.id}'), findsOneWidget);
      await tester.pump(const Duration(seconds: 7));
      await closeApp(tester);
    });
  }

  testWidgets('a phone: a swipe back that starts on the themes goes back too', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await openThemes(tester, size: _phone);
    final from = tester.getCenter(key('theme-card-default'));
    await tester.timedDragFrom(from, const Offset(280, 0), const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(key('settings-appearance-page'), findsNothing);
    expect(key('settings-root'), findsOneWidget);
    await closeApp(tester);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    'a phone: This Device is a page; unfolded it stays open, and back is Appearance with all of it',
    (tester) async {
      await openThemes(tester, size: _phone);
      expect(key('theme-size'), findsNothing);
      await tapKey(tester, 'theme-device');
      for (final row in _device) {
        expectOnScreen(tester, row);
        expectHittable(tester, row);
      }
      tester.view.physicalSize = _wide * tester.view.devicePixelRatio;
      await tester.pumpAndSettle();
      expect(key('settings-device-page'), findsOneWidget);
      await tapKey(tester, 'settings-page-back');
      expect(key('settings-appearance-page'), findsOneWidget);
      expect(key('theme-device'), findsNothing, reason: 'on the page itself');
      for (final row in _device) {
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        expectHittable(tester, row);
      }
      await closeApp(tester);
    },
  );

  testWidgets('a window: the themes stand in even rows, and picking one moves none', (tester) async {
    await openThemes(tester, size: _wide);
    await _add(tester, 20);
    expect(key('theme-shelf'), findsNothing);
    final cards = find.byType(ThemeCard);
    List<Offset> places() => [for (final e in cards.evaluate()) tester.getTopLeft(find.byWidget(e.widget))];
    final before = places();
    expect(before, hasLength(_themes.length + 20));
    final columns = {for (final at in before) at.dx.round()}.length;
    expect({for (final at in before) at.dy.round()}, hasLength((before.length / columns).ceil()));
    await tapKey(tester, 'theme-card-vault:made-up-3');
    final moved = places().first.dy - before.first.dy; // the page scrolled to the card
    expect([for (final at in places()) at.translate(0, -moved)], before);
    await tester.pump(const Duration(seconds: 7));
    await closeApp(tester);
  });

  for (final size in [_phone, _small, _wide]) {
    testWidgets('$size: the largest text fits', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openThemes(tester, size: size);
      expect(tester.takeException(), isNull);
      await tapKey(tester, 'theme-accent-${AccentColor.red.index}');
      expect(containerOf(tester).read(appearanceProvider).accent, AccentColor.red);
      await closeApp(tester);
    });
  }
}

// The app's switch (internal 1036; forui's is iOS's own, too thick, deaf to the theme's
// corners): a tap, a tap on its label or a drag across flips it; disabled it doesn't; its
// corners and the screens' bar's follow Appearance › Corners; a flip taps back through the
// theme's haptics, so Haptic Feedback off silences it.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/design/design.dart';
import 'package:theme_files/theme_files.dart';

import '../layout_rules.dart';

final _switch = find.byKey(const Key('switch'));

/// The app with Appearance's [radius] (Corners) and [haptics].
Future<void> _pump(WidgetTester tester, Widget child, {double? radius, bool haptics = true}) async {
  final options = ThemeOptions(
    custom: ThemeDoc(radius: radius),
    haptics: haptics,
  );
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [appearanceProvider.overrideWith(() => _Fixed(options))],
      child: NoteDuoApp(home: Center(child: child)),
    ),
  );
  await tester.pumpAndSettle();
}

class _Fixed extends Appearance {
  _Fixed(this.options);

  final ThemeOptions options;

  @override
  ThemeOptions build() => options;
}

/// A switch whose flips stick, recording them.
Widget _live(List<bool> flips, {bool start = false, Widget? label, bool enabled = true}) {
  var value = start;
  return StatefulBuilder(
    builder: (context, setState) => AppSwitch(
      key: const Key('switch'),
      value: value,
      enabled: enabled,
      label: label,
      semanticsLabel: 'Sync',
      onChange: (v) {
        flips.add(v);
        setState(() => value = v);
      },
    ),
  );
}

/// The corner of the switch's track.
double _trackCorner(WidgetTester tester) {
  final box = tester.widget<DecoratedBox>(
    find.descendant(of: _switch, matching: find.byType(DecoratedBox)).first,
  );
  final shape = (box.decoration as ShapeDecoration).shape as RoundedSuperellipseBorder;
  return (shape.borderRadius as BorderRadius).topLeft.x;
}

void main() {
  testWidgets('a tap flips it on and off; a tap on its label too; big enough to hit', (tester) async {
    final flips = <bool>[];
    await _pump(tester, _live(flips, label: const Text('Sync on launch')));
    expectHittable(tester, _switch);
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sync on launch'));
    await tester.pumpAndSettle();
    expect(flips, [true, false]);
    expect(
      tester.getSemantics(_switch),
      matchesSemantics(
        hasToggledState: true,
        isToggled: false,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        hasFocusAction: true,
        label: 'Sync on launch',
        isFocusable: true,
      ),
    );
  });

  testWidgets('a drag across flips it; a short one back leaves it', (tester) async {
    final flips = <bool>[];
    await _pump(tester, _live(flips));
    final track = find.descendant(of: _switch, matching: find.byType(SizedBox)).first;
    final rect = tester.getRect(track);
    await tester.dragFrom(rect.centerLeft + const Offset(4, 0), Offset(rect.width, 0));
    await tester.pumpAndSettle();
    expect(flips, [true]);
    final drag = await tester.startGesture(rect.centerRight - const Offset(4, 0));
    await drag.moveBy(const Offset(-20, 0));
    await drag.moveBy(const Offset(18, 0));
    await tester.pump(const Duration(seconds: 1));
    await drag.up();
    await tester.pumpAndSettle();
    expect(flips, [true], reason: 'let go nearer on');
  });

  testWidgets('disabled, nothing flips it', (tester) async {
    final flips = <bool>[];
    await _pump(tester, _live(flips, enabled: false));
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(flips, isEmpty);
  });

  testWidgets('its corners follow the theme’s: a capsule by default and rounder, square with none', (
    tester,
  ) async {
    for (final (radius, capsule) in [(null, true), (2.0, true), (0.0, false)]) {
      await _pump(tester, _live([]), radius: radius);
      final height = tester
          .getSize(find.descendant(of: _switch, matching: find.byType(SizedBox)).first)
          .height;
      expect(_trackCorner(tester), capsule ? height / 2 : 0, reason: 'radius $radius');
    }
  });

  testWidgets('the screens’ bar is square with Corners None, a capsule by default', (tester) async {
    FloatingNavBar bar() => FloatingNavBar(
      items: [
        for (final (i, icon) in [FLucideIcons.house, FLucideIcons.calendar].indexed)
          (key: Key('item-$i'), icon: icon, label: 'Item $i'),
      ],
      selected: 0,
      onSelect: (_) {},
      item: const Size(60, 50),
    );
    double corner() {
      final box = tester.widget<DecoratedBox>(
        find.descendant(of: find.byType(FloatingCapsule), matching: find.byType(DecoratedBox)).first,
      );
      return ((box.decoration as ShapeDecoration).shape as RoundedSuperellipseBorder).borderRadius
          .resolve(TextDirection.ltr)
          .topLeft
          .x;
    }

    await _pump(tester, bar());
    expect(corner(), tester.getSize(find.byType(FloatingCapsule)).height / 2);
    await _pump(tester, bar(), radius: 0);
    expect(corner(), 0);
  });

  testWidgets('a flip taps back, unless Haptic Feedback is off', (tester) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') calls.add(call.method);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await _pump(tester, _live([]));
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(calls, hasLength(1));
    await _pump(tester, _live([]), haptics: false);
    await tester.tap(_switch);
    await tester.pumpAndSettle();
    expect(calls, hasLength(1), reason: 'none more');
  });
}

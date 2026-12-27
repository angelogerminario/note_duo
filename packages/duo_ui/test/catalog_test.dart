// The catalog (package:duo_ui/catalog.dart) has every component of the library, and each holds
// in every look: light and dark, touched and pointed at, a narrow window, large text.
import 'dart:io';

import 'package:duo_ui/catalog.dart';
import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:theme_files/theme_files.dart';

final _parts = [for (final (_, parts) in catalog) ...parts];

String _name(Type type) => '$type'.split('<').first;

typedef _Look = ({Brightness brightness, TargetPlatform platform, double width, double text});

const _phone = (brightness: Brightness.light, platform: TargetPlatform.iOS, width: 393.0, text: 1.0);
const _mac = (brightness: Brightness.light, platform: TargetPlatform.macOS, width: 1100.0, text: 1.0);

/// [part] on a page that scrolls, as the app shows it.
Future<void> _pump(WidgetTester tester, CatalogPart part, _Look look) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(look.width, 900);
  addTearDown(tester.view.reset);
  const options = ThemeOptions();
  final doc = resolveTheme(options, const VaultThemes());
  final scaling = sizeScaling(options, look.platform);
  await tester.pumpWidget(
    WidgetsApp(
      key: UniqueKey(),
      color: const Color(0xFF000000),
      localizationsDelegates: FLocalizations.localizationsDelegates,
      supportedLocales: const [Locale('en', 'US')],
      pageRouteBuilder: <T>(settings, builder) =>
          PageRouteBuilder<T>(settings: settings, pageBuilder: (context, _, _) => builder(context)),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(look.text)),
        child: FBasicTheme(
          data: appTheme(options, look.brightness, look.platform, doc: doc),
          child: ThemeLook(
            doc: doc,
            child: SizeScale(
              scaling: scaling,
              child: FToaster(child: FTooltipGroup(child: overlayRoot(context, child))),
            ),
          ),
        ),
      ),
      home: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Builder(key: part.key, builder: part.builder),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The names of the widgets on screen.
Set<String> _onScreen(WidgetTester tester) => {for (final w in tester.allWidgets) _name(w.runtimeType)};

/// The nodes of [node] and under it.
Iterable<SemanticsNode> _nodes(SemanticsNode node) sync* {
  yield node;
  final children = <SemanticsNode>[];
  node.visitChildren((child) {
    children.add(child);
    return true;
  });
  for (final child in children) {
    yield* _nodes(child);
  }
}

void main() {
  test('every component of the library is in the catalog, or says why not', () {
    final shown = {
      for (final p in _parts) ...{...p.shows, ...p.opens}.map(_name),
    };
    final widgets = <String>{};
    final pattern = RegExp(r'^class ([A-Z]\w*)(?:<.*?>)? extends \w*Widget\b', multiLine: true);
    for (final file in Directory('lib/src').listSync().whereType<File>()) {
      widgets.addAll(pattern.allMatches(file.readAsStringSync()).map((m) => m[1]!));
    }
    expect(widgets.length, greaterThan(60));
    expect(
      widgets.difference({...shown, ...catalogLeftOut.keys}),
      isEmpty,
      reason: 'give them a place in lib/src/catalog, or a line in catalogLeftOut',
    );
    expect(catalogLeftOut.keys.toSet().difference(widgets), isEmpty, reason: 'gone from the library');
    expect(catalogLeftOut.keys.toSet().intersection(shown), isEmpty, reason: 'in the catalog after all');
    expect(_parts.map((p) => p.id).toSet(), hasLength(_parts.length));
  });

  for (final part in _parts) {
    group(part.id, () {
      testWidgets('shows what it says it does', (tester) async {
        await _pump(tester, part, _phone);
        expect(part.shows.map(_name).toSet().difference(_onScreen(tester)), isEmpty);
      });

      testWidgets('fits in every look', (tester) async {
        for (final brightness in Brightness.values) {
          for (final platform in const [TargetPlatform.iOS, TargetPlatform.macOS]) {
            for (final (width, text) in const [(320.0, 1.0), (393.0, 1.3), (1100.0, 1.0)]) {
              final look = (brightness: brightness, platform: platform, width: width, text: text);
              await _pump(tester, part, look);
              expect(tester.takeException(), isNull, reason: '$look');
              expect(tester.getRect(find.byKey(part.key)).right, lessThanOrEqualTo(width), reason: '$look');
            }
          }
        }
      });

      testWidgets('a pointer over it moves nothing; Tab goes round it', (tester) async {
        await _pump(tester, part, _mac);
        final size = tester.getSize(find.byKey(part.key));
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        final buttons = find.descendant(of: find.byKey(part.key), matching: find.byType(FTappable));
        for (final button in buttons.evaluate().toList()) {
          final box = button.renderObject! as RenderBox;
          await mouse.moveTo(box.localToGlobal(box.size.center(Offset.zero)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        await mouse.moveTo(Offset.zero);
        await tester.pumpAndSettle();
        expect(tester.getSize(find.byKey(part.key)), size);

        final reached = <FocusNode>{};
        for (var i = 0; i < 80; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump(const Duration(milliseconds: 50));
          if (!reached.add(FocusManager.instance.primaryFocus!)) break;
        }
        // The tooltips' timers.
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(reached.length, lessThan(80), reason: 'Tab comes back round');
        if (part.shows.contains(FButton) || part.shows.contains(FTextField)) {
          expect(reached.length, greaterThanOrEqualTo(3));
        }
      });

      testWidgets('a screen reader: every control has a name, what is off can’t be pressed', (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(tester, part, _phone);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        for (final state in tester.widgetList<CatalogState>(find.byType(CatalogState)).where((s) => s.off)) {
          final root = tester.getSemantics(find.byWidget(state.child));
          final words = [
            for (final node in _nodes(root)) node.getSemanticsData().label + node.getSemanticsData().value,
          ].join();
          expect(words, isNotEmpty, reason: '${part.title}, ${state.name}: read out');
          final live = [
            for (final node in _nodes(root))
              if (node.getSemanticsData().hasAction(SemanticsAction.tap)) node.getSemanticsData().label,
          ];
          expect(live, isEmpty, reason: '${part.title}, ${state.name}');
        }
        handle.dispose();
      });
    });
  }

  testWidgets('what the buttons open has what the catalog says, and closes', (tester) async {
    final seen = <String>{};
    final openers = find.byWidgetPredicate((w) => w.key is ValueKey<String> && '${w.key}'.contains('open-'));
    for (final look in const [_phone, _mac]) {
      for (final part in _parts.where((p) => p.opens.isNotEmpty)) {
        await _pump(tester, part, look);
        final spinners = find.byKey(const Key('gallery-spinners'));
        if (tester.any(spinners)) {
          await tester.tap(spinners);
          await tester.pump(const Duration(milliseconds: 400));
          seen.addAll(_onScreen(tester));
          await tester.tap(spinners);
          await tester.pumpAndSettle();
        }
        for (final key in [for (final w in tester.widgetList(openers)) w.key!]) {
          final before = _onScreen(tester);
          await tester.tap(find.byKey(key));
          if (key == const Key('open-working')) {
            // Its wheel turns until the work is done.
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 500));
          } else {
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull, reason: '$key');
          final after = _onScreen(tester);
          expect(after.difference(before), isNotEmpty, reason: '$key opened nothing');
          seen.addAll(after);
          if (key == const Key('open-toast')) {
            await tester.tap(find.text('Close'));
          } else if (key == const Key('open-notice')) {
            await tester.tap(find.text('Undo'));
          } else {
            // Outside it: every one of them closes so.
            await tester.tapAt(const Offset(4, 4));
          }
          await tester.pumpAndSettle(const Duration(milliseconds: 100));
          await tester.pump(const Duration(seconds: 6));
          await tester.pumpAndSettle();
          expect(tester.any(find.byKey(key).hitTestable()), isTrue, reason: '$key: what it opened closed');
        }
      }
    }
    final opens = {for (final p in _parts) ...p.opens}.map(_name).toSet();
    expect(opens.difference(seen), isEmpty);
  });

  testWidgets('each motion plays, and settles; with Reduce Motion it just changes', (tester) async {
    for (final still in const [false, true]) {
      tester.platformDispatcher.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(
        disableAnimations: still,
      );
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      for (final (_, parts) in catalog.where((g) => g.$1 == 'Motion')) {
        for (final part in parts) {
          await _pump(tester, part, _phone);
          final plays = find.byWidgetPredicate((w) => '${w.key}'.contains('play-'));
          expect(plays, findsWidgets);
          for (final key in [for (final w in tester.widgetList(plays)) w.key!]) {
            for (var i = 0; i < 2; i++) {
              await tester.ensureVisible(find.byKey(key));
              await tester.tap(find.byKey(key));
              await tester.pump(const Duration(milliseconds: 80));
              expect(tester.takeException(), isNull, reason: '$key');
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull, reason: '$key');
            }
          }
        }
      }
    }
  });
}

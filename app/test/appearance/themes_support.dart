// What the tests of the themes share: Settings › Appearance opened on a phone or in a window,
// and a network with a theme file, `ocean`, in it.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart';

import '../shell/support.dart';

/// Where [ocean] is.
const oceanLink = 'https://example.com/ocean.theme.json';

/// A theme file without a name, naming a font the app doesn't bundle.
final ocean = jsonEncode({
  'format': 'noteduo-theme',
  'version': 1,
  'fonts': {'app': 'Architects Daughter', 'note': 'Architects Daughter'},
  'radius': 0.8,
  'light': {'background': '#F0F8FF', 'foreground': '#002233', 'primary': '#0077CC'},
  'dark': {'background': '#001122', 'foreground': '#E0F0FF', 'primary': '#3399FF'},
});

/// The network: [ocean] and Google Fonts' Architects Daughter; nothing else.
final class FakeWeb {
  final asked = <Uri>[];

  /// While set, nothing answers: no connection.
  bool offline = false;

  /// Held until completed, when set: a slow answer.
  Completer<void>? slow;

  Future<Uint8List> call(Uri uri) async {
    asked.add(uri);
    await slow?.future;
    if (offline) throw const WebFetchFailure('No connection to the server.');
    if (uri.toString() == oceanLink) return utf8.encode(ocean);
    if (uri.host == 'fonts.googleapis.com') {
      return utf8.encode('''
@font-face {
  font-family: 'Architects Daughter';
  font-style: normal;
  font-weight: 400;
  src: url(https://fonts.gstatic.com/s/ad/v1/regular.ttf) format('truetype');
}''');
    }
    if (uri.host == 'fonts.gstatic.com') return Uint8List.fromList([0, 1, 0, 0]);
    throw const WebFetchFailure('Not found.', status: 404);
  }
}

Finder key(String key) => find.byKey(Key(key));

Future<void> tapKey(WidgetTester tester, String id) async {
  await tester.ensureVisible(key(id));
  await tester.pumpAndSettle();
  await tester.tap(key(id));
  await tester.pumpAndSettle();
}

Future<void> typeIn(WidgetTester tester, String id, String text) async {
  await tester.enterText(find.descendant(of: key(id), matching: find.byType(EditableText)), text);
  await tester.pumpAndSettle();
}

/// Opens Settings › Appearance over Alpha, or the vaults in [store].
Future<void> openThemes(
  WidgetTester tester, {
  FakeThemeFiles? files,
  FakeWeb? web,
  MemoryVaultRegistryStore? store,
  Size size = const Size(590, 1200),
}) async {
  await pumpNoteDuo(
    tester,
    await hostWith(const {'Ideas.md': '# Ideas'}),
    store ?? alphaOpen(),
    themeFiles: files,
    web: web?.call,
    size: size,
  );
  await press(tester, LogicalKeyboardKey.comma, meta: true);
  if (key('settings-appearance').evaluate().isNotEmpty) {
    await tapKey(tester, 'settings-appearance');
  } else {
    await tester.tap(settingsNav('appearance'));
    await tester.pumpAndSettle();
  }
  expect(key('settings-appearance-page'), findsOneWidget);
}

BuildContext themesPage(WidgetTester tester) => tester.element(key('settings-appearance-page'));

/// Opens the menu of theme [id] by a long press on its card.
Future<void> themeMenuOf(WidgetTester tester, String id) async {
  await tester.ensureVisible(key('theme-card-$id'));
  await tester.pumpAndSettle();
  await tester.longPress(key('theme-card-$id'));
  await tester.pumpAndSettle();
}

/// The look kept in the vault.
Future<Map<String, Object?>?> keptLook(WidgetTester tester) async =>
    await sessionOf(tester).vault.readMetadata('appearance') as Map<String, Object?>?;

/// The themes kept in the vault, by id.
Future<Map<Object?, Object?>> keptThemes(WidgetTester tester) async {
  final saved = await sessionOf(tester).vault.readMetadata('themes') as Map<String, Object?>?;
  return saved?['themes'] as Map<Object?, Object?>? ?? const {};
}

/// Waits a notice out (a toast goes by itself), then closes the app.
Future<void> closeThemes(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 6));
  await tester.pumpAndSettle();
  await closeApp(tester);
}

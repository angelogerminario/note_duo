// Settings as a screen of its own: a sidebar of pages in a regular window, the list and its pages in
// a compact one, the page kept across a fold, Escape, opened once, and the vault lock's cover over
// it. Mock files in memory.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/settings/settings.dart';
import 'package:note_duo/services/services.dart';

import '../../shell/support.dart';

const _notes = {'Ideas.md': '# Ideas'};

Finder _key(String key) => find.byKey(Key(key));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Resizes the window to [size] (logical), as a fold or Split View does.
Future<void> _resize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size * tester.view.devicePixelRatio;
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a regular window: the sidebar, the vault first, About › Error Log and back', (tester) async {
    await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen(), size: const Size(1200, 800));
    await press(tester, LogicalKeyboardKey.comma, meta: true);
    expect(_key('settings-sidebar'), findsOneWidget);
    expect(find.text('Current Vault'), findsOneWidget);
    expect(_key('settings-vault-page'), findsOneWidget, reason: 'the first page');
    expect(find.descendant(of: _key('settings-vault'), matching: find.text('Alpha')), findsOneWidget);

    for (final setting in ['folder-notes', 'folder-drawings', 'show-planner-files']) {
      expect(_key(setting), findsOneWidget, reason: '$setting: on the vault’s one page');
    }
    await _tap(tester, settingsNav('about'));
    await _tap(tester, _key('settings-error-log'));
    expect(_key('settings-errorLog-page'), findsOneWidget);
    expect(_key('panel-back'), findsNothing);
    expect(
      find.descendant(of: _key('settings-page-title'), matching: _key('settings-page-back')),
      findsOneWidget,
      reason: 'the way back in the page’s part of the bar',
    );
    await _tap(tester, _key('settings-page-back'));
    expect(_key('settings-about-page'), findsOneWidget);

    await press(tester, LogicalKeyboardKey.escape);
    expect(_key('settings-screen'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a regular window: another page is there at once, its title too', (tester) async {
    await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen(), size: const Size(1200, 800));
    await press(tester, LogicalKeyboardKey.comma, meta: true);
    await _tap(tester, settingsNav('appearance'));
    await tester.ensureVisible(_key('theme-reset'));
    await tester.pumpAndSettle();
    final scrolled = tester.getRect(_key('theme-reset')).top;
    await _tap(tester, settingsNav('vault'));
    await tester.tap(settingsNav('editor'));
    await tester.pump();
    expect(_key('settings-vault-page'), findsNothing);
    expect(_key('settings-editor-page'), findsOneWidget);
    final title = _key('settings-page-title');
    expect(find.descendant(of: title, matching: find.text('Editor')), findsOneWidget);
    expect(find.descendant(of: title, matching: find.text('Vault')), findsNothing);
    await tester.pumpAndSettle();

    // A page scrolled down is found where it was (internal 1038).
    await _tap(tester, settingsNav('appearance'));
    expect(tester.getRect(_key('theme-reset')).top, scrolled, reason: 'its scroll kept');

    // Nothing in the page scrolls up and down on its own: its groups are plain boxes (internal 1040),
    // so none takes the page's offset and springs back (internal 1039).
    expect(_key('settings-appearance-page'), findsOneWidget);
    expect(
      find.descendant(
        of: _key('settings-appearance-page'),
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == .vertical,
        ),
      ),
      findsNothing,
    );
    await closeApp(tester);
  });

  /// Where the swipe starts: at the edge, or on iOS anywhere.
  final starts = ValueVariant({
    (5.0, TargetPlatform.android),
    (5.0, TargetPlatform.iOS),
    (90.0, TargetPlatform.iOS),
  });
  testWidgets('a phone: a swipe goes back a page (the Error Log to About to the list), '
      'then out of Settings', (tester) async {
    final (x, platform) = starts.currentValue!;
    debugDefaultTargetPlatformOverride = platform;
    await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen(), size: const Size(400, 800));
    Future<void> swipe() async {
      await tester.timedDragFrom(Offset(x, 400), const Offset(300, 0), const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
    }

    await press(tester, LogicalKeyboardKey.comma, meta: true);
    await _tap(tester, _key('settings-error-log'));
    expect(_key('settings-errorLog-page'), findsOneWidget);
    await swipe();
    expect(_key('settings-errorLog-page'), findsNothing);
    expect(_key('settings-about-page'), findsOneWidget, reason: 'back to About');
    await swipe();
    expect(_key('settings-root'), findsOneWidget, reason: 'back to the list');
    expect(_key('settings-about-page'), findsNothing);
    await swipe();
    expect(_key('settings-screen'), findsNothing, reason: 'from the list, out');
    await closeApp(tester);
    debugDefaultTargetPlatformOverride = null;
  }, variant: starts);

  testWidgets('a fold keeps the page open; the list comes back on a phone', (tester) async {
    await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen());
    await press(tester, LogicalKeyboardKey.comma, meta: true);
    await _tap(tester, _key('settings-folders'));
    expect(find.text('Vault'), findsOneWidget, reason: 'the app bar says which page');

    await _resize(tester, const Size(1200, 800)); // unfolded
    expect(_key('settings-sidebar'), findsOneWidget);
    expect(_key('settings-vault-page'), findsOneWidget);
    expect(find.descendant(of: _key('settings-page-title'), matching: find.text('Vault')), findsOneWidget);
    expect(_key('settings-vault'), findsOneWidget, reason: 'the vault at its top');
    await _tap(tester, settingsNav('appearance'));

    await _resize(tester, const Size(590, 1200)); // folded
    expect(_key('settings-sidebar'), findsNothing);
    expect(_key('settings-appearance-page'), findsOneWidget);
    await _tap(tester, _key('settings-back'));
    expect(_key('settings-root'), findsOneWidget);
    await _tap(tester, _key('settings-back'));
    expect(_key('settings-screen'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('opened again while it shows: still one Settings', (tester) async {
    await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen());
    await press(tester, LogicalKeyboardKey.comma, meta: true);
    openSettings(tester.element(find.byType(SettingsScreen)));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen, skipOffstage: false), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the vault lock covers Settings too', (tester) async {
    await pumpNoteDuo(
      tester,
      FakeVaultHost(),
      MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      preferences: MemoryPreferencesStore({
        'vaultLock': {
          'a': {'isEnabled': true, 'requireAfter': 0},
        },
      }),
      auth: FakeDeviceAuth(),
    );
    expect(_key('vault-lock-cover'), findsNothing, reason: 'Face ID said yes at launch');
    await press(tester, LogicalKeyboardKey.comma, meta: true);
    expect(_key('settings-root'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(_key('vault-lock-cover'), findsOneWidget);
    final back = tester.getCenter(_key('settings-back'));
    final hits = tester.hitTestOnBinding(back).path.map((e) => e.target);
    expect(
      hits.whereType<RenderObject>().any((r) => r == tester.renderObject(_key('vault-lock-cover'))),
      isTrue,
      reason: 'the cover is above Settings and takes its taps',
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    await closeApp(tester);
  });
}

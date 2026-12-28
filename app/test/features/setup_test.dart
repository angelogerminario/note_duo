// The first setup: after the first vault is made, the look as it is or by hand, then a page before each
// of the system's questions. It goes on where the app was closed, and nobody who used the app before
// gets it.
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/platform/device_calendars.dart';
import 'package:note_duo/platform/notifications.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/shell/workspace_screen.dart';
import 'package:vault/vault.dart' show MemoryFileSystem;

import '../bootstrap/support.dart';
import '../layout_rules.dart';
import '../planner_data/fake_calendars.dart';
import '../planner_data/fake_notifications.dart';

final _app = find.byType(WorkspaceScreen), _welcome = find.byKey(const Key('vault-kinds'));

Finder _key(String key) => find.byKey(Key(key));
Finder _page(String id) => _key('setup-$id');

/// One device: what is on it, kept while the app is closed and opened again.
class _Device {
  _Device({Map<String, Object?>? preferences}) : preferences = MemoryPreferencesStore(preferences);

  final host = FakeVaultHost();
  final vaults = MemoryVaultRegistryStore();
  final MemoryPreferencesStore preferences;
  Notifications notifications = FakeNotifications();
  DeviceCalendars calendars = FakeCalendars();

  FakeNotifications get asksNotify => notifications as FakeNotifications;
  FakeCalendars get asksCalendars => calendars as FakeCalendars;

  Object? get step => preferences.saved?['setup.step'];

  Future<void> open(WidgetTester tester, {Size size = const Size(393, 852)}) => pumpNoteDuo(
    tester,
    host,
    vaults,
    preferences: preferences,
    size: size,
    notifications: notifications,
    overrides: [deviceCalendarsProvider.overrideWithValue(calendars)],
  );

  Future<Map<String, Object?>> look(String id) async =>
      jsonDecode(utf8.decode(await host.files[id]!.read('.noteduo/appearance.json'))) as Map<String, Object?>;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

Future<void> _makeVault(WidgetTester tester) async {
  await _tap(tester, 'vault-kind-builtIn');
  await _tap(tester, 'vault-create');
}

void main() {
  testWidgets('the default settings: one tap, then a page for each question', (tester) async {
    final device = _Device();
    await device.open(tester);
    await _makeVault(tester);
    expect(_page('simple'), findsOneWidget);
    expect(_app, findsNothing);
    final before = await device.look('new1');
    await _tap(tester, 'setup-simple-next');
    expect(_page('notifications'), findsOneWidget);
    expect(device.asksNotify.asked, 0, reason: 'the page comes before the question');
    await _tap(tester, 'setup-notifications-next');
    expect(device.asksNotify.asked, 1);
    expect(_page('calendars'), findsOneWidget);
    expect(device.asksCalendars.asked, 0);
    await _tap(tester, 'setup-calendars-next');
    expect(device.asksCalendars.asked, 1);
    expect(_app, findsOneWidget);
    expect(device.step, 'done');
    expect(await device.look('new1'), before, reason: 'the look is left as it is');
    await closeApp(tester);

    await device.open(tester);
    expect(_app, findsOneWidget, reason: 'once');
    expect((device.asksNotify.asked, device.asksCalendars.asked), (1, 1));
    await closeApp(tester);
  });

  testWidgets('by hand: the vault keeps the look picked, Back goes a page back', (tester) async {
    final device = _Device();
    await device.open(tester);
    await _makeVault(tester);
    await _tap(tester, 'setup-simple-other');
    expect(_page('theme'), findsOneWidget);
    await _tap(tester, 'theme-mode-2');
    expect(tester.element(_page('theme')).theme.colors.brightness, Brightness.dark, reason: 'seen at once');
    await tester.tap(find.text('Greenhouse'));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing, reason: 'the grid is right there');
    await _tap(tester, 'setup-theme-next');
    await _tap(tester, 'panel-back');
    expect(_page('theme'), findsOneWidget);
    await _tap(tester, 'setup-theme-next');
    expect(_page('details'), findsOneWidget);
    for (final row in ['theme-roundness', 'theme-contrast']) {
      await tester.ensureVisible(_key(row));
      expectOnScreen(tester, _key(row));
    }
    await _tap(tester, 'setup-details-next');
    expect(_page('notifications'), findsOneWidget);
    expect(_key('panel-back'), findsNothing);
    final look = await device.look('new1');
    expect((look['theme'], look['mode']), ('builtin:greenhouse', 'dark'));
    await closeApp(tester);
  });

  testWidgets('Not Now asks nothing, a no goes on; both can be changed later', (tester) async {
    final device = _Device()..calendars = FakeCalendars(says: CalendarAccess.denied);
    await device.open(tester);
    await _makeVault(tester);
    await _tap(tester, 'setup-simple-next');
    await _tap(tester, 'setup-notifications-other');
    await _tap(tester, 'setup-calendars-next');
    expect(_app, findsOneWidget);
    expect((device.asksNotify.asked, device.asksCalendars.asked), (0, 1));
    expect(device.preferences.saved?['planner.notifyAsked'], isNull, reason: 'Settings can still ask');
    await closeApp(tester);

    final other = _Device()..notifications = FakeNotifications(says: false);
    await other.open(tester);
    await _makeVault(tester);
    await _tap(tester, 'setup-simple-next');
    await _tap(tester, 'setup-notifications-next');
    expect(other.asksNotify.asked, 1);
    await _tap(tester, 'setup-calendars-other');
    expect(_app, findsOneWidget);
    expect(other.asksCalendars.asked, 0);
    expect(other.asksCalendars.status, CalendarAccess.notAsked);
    await closeApp(tester);
  });

  testWidgets('no page for what the system doesn’t have or has answered', (tester) async {
    final device = _Device()
      ..notifications = const NoNotifications()
      ..calendars = const NoDeviceCalendars();
    await device.open(tester);
    await _makeVault(tester);
    await _tap(tester, 'setup-simple-next');
    expect(_app, findsOneWidget);
    await closeApp(tester);

    final answered = _Device()
      ..notifications = FakeNotifications(isAllowed: true)
      ..calendars = FakeCalendars(status: CalendarAccess.denied);
    await answered.open(tester);
    await _makeVault(tester);
    await _tap(tester, 'setup-simple-next');
    expect(_app, findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('closed in the middle, it goes on there', (tester) async {
    final device = _Device();
    await device.open(tester);
    await _makeVault(tester);
    await _tap(tester, 'setup-simple-other');
    await _tap(tester, 'setup-theme-next');
    await closeApp(tester);
    await device.open(tester);
    expect(_page('details'), findsOneWidget);
    await _tap(tester, 'setup-details-next');
    await closeApp(tester);

    // Answered outside meanwhile: its page has nothing left to ask.
    device.asksNotify.isAllowed = true;
    await device.open(tester);
    expect(_page('calendars'), findsOneWidget);
    await _tap(tester, 'setup-calendars-other');
    expect(_app, findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('closed on the welcome page, it still follows the vault', (tester) async {
    final device = _Device();
    await device.open(tester);
    expect(_welcome, findsOneWidget);
    await closeApp(tester);
    await device.open(tester);
    await _makeVault(tester);
    expect(_page('simple'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a device in use before gets none: with a vault, or without one left', (tester) async {
    final device = _Device();
    device.vaults.list = const VaultList([vaultA], 'a');
    await device.open(tester);
    expect(_app, findsOneWidget);
    expect(device.asksNotify.asked, 0);
    await closeApp(tester);

    final emptied = _Device(preferences: {'planner.showDone': true});
    await emptied.open(tester);
    await _makeVault(tester);
    expect(_app, findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a step of a later version is over', (tester) async {
    final device = _Device(preferences: {'setup.step': 'something new'});
    device.vaults.list = const VaultList([vaultA], 'a');
    await device.open(tester);
    expect(_app, findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a vault with a look of its own is only asked for the permissions', (tester) async {
    final files = MemoryFileSystem();
    await files.createFolder('.noteduo');
    await files.write('.noteduo/appearance.json', utf8.encode('{"accent":"red","version":2}'));
    final device = _Device();
    device.host
      ..files['f'] = files
      ..nextPick = const VaultRecord(
        id: 'f',
        kind: VaultKind.folder,
        name: 'Uni',
        bookmark: '',
        editable: true,
      );
    await device.open(tester);
    await _tap(tester, 'vault-kind-folder');
    expect(_page('notifications'), findsOneWidget);
    expect((await device.look('f'))['accent'], 'red');
    await closeApp(tester);
  });

  for (final (size, text) in const [
    (Size(320, 568), 1.0),
    (Size(375, 667), 1.0),
    (Size(393, 852), 2.0),
    (Size(669, 951), 1.0),
    (Size(951, 669), 1.0),
    (Size(852, 393), 1.0),
    (Size(820, 1180), 1.0),
    (Size(1100, 760), 1.0),
    (Size(1100, 760), 2.0),
  ]) {
    for (final brightness in Brightness.values) {
      testWidgets('every page’s buttons can be reached at $size, text ×$text, ${brightness.name}', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final device = _Device();
        await device.open(tester, size: size);
        await _makeVault(tester);
        tester.platformDispatcher.textScaleFactorTestValue = text;
        await tester.pumpAndSettle();
        for (final (id, buttons, go) in const [
          ('simple', ['next', 'other'], 'other'),
          ('theme', ['next'], 'next'),
          ('details', ['next'], 'next'),
          ('notifications', ['next', 'other'], 'other'),
          ('calendars', ['next', 'other'], 'other'),
        ]) {
          expect(_page(id), findsOneWidget);
          for (final b in buttons) {
            final button = _key('setup-$id-$b');
            await tester.ensureVisible(button);
            await tester.pumpAndSettle();
            expectOnScreen(tester, button, reason: '$id $b');
            expectHittable(tester, button);
            expect(button.hitTestable(), findsOneWidget, reason: '$id $b');
          }
          await _tap(tester, 'setup-$id-$go');
        }
        expect(_app, findsOneWidget);
        await closeApp(tester);
      });
    }
  }
}

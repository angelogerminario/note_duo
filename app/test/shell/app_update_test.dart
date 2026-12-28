// The app's own updates (internal 1598, 1608): the sidebar's row, Settings › About's card and its
// switch, and the notice after an update. The runner (Sparkle) is a fake; mock files in memory.
import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/app_updates.dart';
import 'package:note_duo/services/services.dart';

import 'support.dart';

final class FakeUpdates implements AppUpdates {
  FakeUpdates({this.supported = true});

  final bool supported;
  final calls = <String>[];
  final _reports = StreamController<UpdateReport>.broadcast(sync: true);

  void say(Map<String, Object?> message) => _reports.add(UpdateReport.of(message)!);
  void tell(UpdateReport report) => _reports.add(report);

  @override
  Stream<UpdateReport> get reports => _reports.stream;
  @override
  Future<bool> start({required bool automatic}) async {
    calls.add('start $automatic');
    return supported;
  }

  @override
  Future<void> setAutomatic(bool automatic) async => calls.add('automatic $automatic');
  @override
  Future<void> check() async => calls.add('check');
  @override
  Future<void> install() async => calls.add('install');
  @override
  Future<void> cancel() async => calls.add('cancel');
  @override
  Future<void> restart() async => calls.add('restart');
}

const _next = {
  'version': '0.2.0',
  'build': '202701010000',
  'notes': '- Faster search\n- Tables',
  'size': 118000000,
};

Finder _key(String key) => find.byKey(Key(key));

Future<void> _pump(
  WidgetTester tester,
  FakeUpdates updates, {
  MemoryPreferencesStore? preferences,
  String own = '202612230000',
  String version = '0.1.0',
  Size size = const Size(1200, 900),
}) async => pumpNoteDuo(
  tester,
  await hostWith({'Ideas.md': '# Ideas'}),
  alphaOpen(),
  size: size,
  preferences: preferences,
  overrides: [
    appUpdatesProvider.overrideWithValue(updates),
    ownBuildProvider.overrideWithValue(own),
    ownVersionProvider.overrideWithValue(version),
  ],
);

void main() {
  testWidgets('a newer version: a row in the sidebar, its download in About, a restart', (tester) async {
    final updates = FakeUpdates();
    final preferences = MemoryPreferencesStore();
    await _pump(tester, updates, preferences: preferences);
    expect(updates.calls, ['start true']);
    expect(_key('sidebar-update'), findsNothing);

    updates.say({'state': 'found', ..._next});
    await tester.pumpAndSettle();
    await tester.tap(_key('sidebar-update'));
    await tester.pumpAndSettle();
    expect(find.text('Note Duo 0.2.0 is available'), findsOneWidget);
    expect(find.text('Faster search'), findsNothing);
    await tester.tap(_key('update-whats-new'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: _key('release-0.2.0'), matching: find.text('Faster search')), findsOneWidget);
    expect(find.descendant(of: _key('release-0.2.0'), matching: _key('release-installed')), findsNothing);
    expect(find.descendant(of: _key('release-0.1.0'), matching: _key('release-installed')), findsOneWidget);
    expect(
      tester.getTopLeft(_key('release-0.2.0')).dy,
      lessThan(tester.getTopLeft(_key('release-0.1.1')).dy),
    );
    await tester.tap(_key('settings-page-back'));
    await tester.pumpAndSettle();

    await tester.tap(_key('update-install'));
    expect(updates.calls.last, 'install');
    updates.say({'state': 'loading', ..._next, 'received': 59000000, 'total': 118000000});
    await tester.pumpAndSettle();
    expect(find.text('59 MB of 118 MB'), findsOneWidget);
    expect(find.descendant(of: _key('sidebar-update'), matching: find.text('50%')), findsOneWidget);
    await tester.tap(_key('update-cancel'));
    expect(updates.calls.last, 'cancel');

    updates.say({'state': 'ready', ..._next});
    await tester.pumpAndSettle();
    expect(preferences.saved!['updates.awaited'], {
      'build': '202701010000',
      'version': '0.2.0',
      'notes': '- Faster search\n- Tables',
    });
    await tester.tap(_key('update-restart'));
    await tester.pumpAndSettle();
    expect(updates.calls.last, 'restart');
  });

  testWidgets('where the app can’t replace itself, About offers the download', (tester) async {
    final updates = FakeUpdates();
    await _pump(tester, updates);
    updates.tell(const UpdateReport(UpdateStage.found, version: '0.2.0', size: 118000000, byHand: true));
    await tester.pumpAndSettle();
    await tester.tap(_key('sidebar-update'));
    await tester.pumpAndSettle();
    expect(find.text('Note Duo 0.2.0 is available'), findsOneWidget);
    expect(find.descendant(of: _key('update-install'), matching: find.text('Download')), findsOneWidget);
    await tester.tap(_key('update-install'));
    await tester.pumpAndSettle();
    expect(updates.calls.last, 'install');
  });

  testWidgets('a phone: a row on Home, and Settings says it in full', (tester) async {
    final updates = FakeUpdates();
    await _pump(tester, updates, size: const Size(590, 900));
    expect(_key('sidebar-update'), findsNothing);
    updates.tell(const UpdateReport(UpdateStage.failed, error: 'HTTP 404'));
    await tester.pumpAndSettle();
    expect(_key('sidebar-update'), findsNothing);
    await tester.tap(_key('open-settings'));
    await tester.pumpAndSettle();
    for (final words in ['Couldn’t check for updates', 'See the Error Log. Note Duo will try again later.']) {
      final text = tester.renderObject<RenderParagraph>(find.text(words, skipOffstage: false));
      expect(text.didExceedMaxLines, isFalse, reason: words);
    }
    await tester.tap(_key('settings-back'));
    await tester.pumpAndSettle();
    updates.tell(const UpdateReport(UpdateStage.found, version: '0.2.0', byHand: true));
    await tester.pumpAndSettle();
    await tester.tap(_key('sidebar-update'));
    await tester.pumpAndSettle();
    await tester.tap(_key('update-install'));
    await tester.pumpAndSettle();
    expect(updates.calls.last, 'install');
  });

  testWidgets('About: up to date, no connection, and the daily look switched off', (tester) async {
    final updates = FakeUpdates();
    final preferences = MemoryPreferencesStore();
    await _pump(tester, updates, preferences: preferences);
    await tester.tap(_key('open-settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: _key('settings-sidebar'), matching: find.text('About')));
    await tester.pumpAndSettle();
    await tester.tap(_key('update-check'));
    expect(updates.calls.last, 'check');
    updates.say({'state': 'current', 'checked': DateTime.now().millisecondsSinceEpoch});
    await tester.pumpAndSettle();
    expect(find.text('Note Duo is up to date'), findsOneWidget);
    expect(find.textContaining('Checked today'), findsOneWidget);

    updates.say({'state': 'failed', 'error': 'Offline', 'offline': true});
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t check for updates'), findsOneWidget);
    expect(_key('sidebar-update'), findsNothing, reason: 'a failed look is no news');

    await tester.tap(_key('update-automatic'));
    await tester.pumpAndSettle();
    expect(updates.calls.last, 'automatic false');
    expect(preferences.saved!['updates.check'], false);
  });

  testWidgets('a build that can’t update itself shows nothing of it', (tester) async {
    await _pump(tester, FakeUpdates(supported: false));
    await tester.tap(_key('open-settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: _key('settings-sidebar'), matching: find.text('About')));
    await tester.pumpAndSettle();
    expect(_key('settings-version'), findsOneWidget);
    await tester.tap(_key('settings-version'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: _key('settings-page-title'), matching: find.text('What’s New')),
      findsOneWidget,
    );
    await tester.tap(_key('settings-page-back'));
    await tester.pumpAndSettle();
    expect(_key('update-card'), findsNothing);
    expect(_key('update-automatic'), findsNothing);
  });

  testWidgets('after an update: said once, with what is new', (tester) async {
    final preferences = MemoryPreferencesStore({
      'updates.awaited': {'build': '202701010000', 'version': '0.2.0', 'notes': '- Faster search'},
    });
    await _pump(tester, FakeUpdates(), preferences: preferences, own: '202701010000', version: '0.1.2');
    expect(find.text('Updated to 0.2.0'), findsOneWidget);
    await tester.tap(_key('notice-offer'));
    await tester.pumpAndSettle();
    expect(_key('settings-whatsNew-page'), findsOneWidget, reason: 'every version, this one marked');
    expect(find.descendant(of: _key('release-0.1.2'), matching: _key('release-installed')), findsOneWidget);
    expect(preferences.saved!.containsKey('updates.awaited'), isFalse, reason: 'never said again');
  });

  testWidgets('a version made ready but not installed yet is still waited for', (tester) async {
    final preferences = MemoryPreferencesStore({
      'updates.awaited': {'build': '202701010000', 'version': '0.2.0', 'notes': ''},
    });
    await _pump(tester, FakeUpdates(), preferences: preferences);
    expect(_key('updated-notice'), findsNothing);
    expect(preferences.saved!.containsKey('updates.awaited'), isTrue);
  });

  test('a message of an unknown state is left out; notes are lines without their dashes', () {
    expect(UpdateReport.of({'state': 'dancing'}), isNull);
    expect(UpdateReport.of('found'), isNull);
    expect(releaseLines('- One\n\n* Two\nThree'), ['One', 'Two', 'Three']);
  });
}

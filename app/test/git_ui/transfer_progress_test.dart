// Downloads and uploads show how far they are: a bar in the sync panel, a
// row in the sidebar for a long one, and in the setup's last step the first upload.
import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/git_ui/git_words.dart';
import 'package:note_duo/git_ui/sync_status.dart';
import 'package:note_duo/git_ui/sync_words.dart';
import 'package:note_duo/services/services.dart';
import 'package:sync/sync.dart';

import '../bootstrap/support.dart';
import '../features/calendar/support.dart' show loadFonts;
import '../layout_rules.dart';
import 'fake_sync.dart';

const _mb = 1000 * 1000;
const _uploading = GitProgress(GitPhase.uploading, completed: 3 * _mb, total: 12 * _mb);
const _downloading = GitProgress(GitPhase.downloading, completed: 2 * _mb, fraction: 0.4);

Future<FakeSync> _pump(WidgetTester tester, SyncState first, {Size size = const Size(393, 852)}) async {
  final sync = FakeSync(first);
  await pumpNoteDuo(
    tester,
    FakeVaultHost(),
    MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
    sync: sync,
    size: size,
  );
  await tester.pumpAndSettle();
  return sync;
}

/// The bar a [row] shows filled so far; null when it only runs along.
double? _share(WidgetTester tester, String row) {
  final bar = find.descendant(of: key(row), matching: find.byType(FDeterminateProgress));
  return bar.evaluate().isEmpty ? null : tester.widget<FDeterminateProgress>(bar).value;
}

void main() {
  setUpAll(loadFonts); // the words' real width: whether a line wraps

  test('in words: how much, and of how much where it is known', () {
    final now = DateTime(2026, 12, 19);
    expect(gitProgressLabel(_uploading), 'Uploading 3.0 MB of 12 MB…');
    expect(gitProgressLabel(_downloading), 'Downloading 2.0 MB…');
    expect(
      syncStatusLine(state(phase: SyncPhase.uploading, progress: _uploading), now),
      'Uploading 3.0 MB of 12 MB…',
    );
    expect(
      syncStatusLine(
        state(phase: SyncPhase.downloading, progress: const GitProgress(GitPhase.indexing)),
        now,
      ),
      'Unpacking…',
    );
    expect(syncStatusLine(state(phase: SyncPhase.uploading), now), 'Uploading…');
  });

  testWidgets('the panel: a bar that fills, nothing under it moving', (tester) async {
    final sync = await _pump(tester, state(lastSync: DateTime.now()));
    await tester.tap(key('git-sync-status'));
    await tester.pumpAndSettle();
    expect(key('sync-progress'), findsNothing);
    final below = tester.getTopLeft(key('sync-uploads')).dy;
    final still = closeTo(below, 0.5);

    sync.state = state(phase: SyncPhase.checking);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(key('sync-progress'), findsOneWidget);
    expect(_share(tester, 'sync-progress'), isNull);
    expect(tester.getTopLeft(key('sync-uploads')).dy, still);

    sync.state = state(phase: SyncPhase.downloading, progress: _downloading);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_share(tester, 'sync-progress'), 0.4);
    expect(tester.getTopLeft(key('sync-uploads')).dy, still);
    sync.state = state(phase: SyncPhase.uploading, progress: _uploading);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_share(tester, 'sync-progress'), 0.25);
    expect(find.text('3.0 MB of 12 MB'), findsOneWidget);
    expect(tester.getTopLeft(key('sync-uploads')).dy, still);

    sync.state = state(lastSync: DateTime.now());
    await tester.pumpAndSettle();
    expect(key('sync-progress'), findsNothing);
    expect(tester.getTopLeft(key('sync-uploads')).dy, still);
    await closeApp(tester);
  });

  testWidgets('the sidebar: a long one has a row until the sync is done; a short one never', (tester) async {
    final sync = await _pump(tester, state(lastSync: DateTime.now()));

    // Short: done before the row's patience ends.
    sync.state = state(phase: SyncPhase.uploading, progress: _uploading);
    await tester.pump(SyncTransferRow.patience ~/ 2);
    sync.state = state(lastSync: DateTime.now());
    await tester.pump(SyncTransferRow.patience * 2);
    expect(key('sync-transfer'), findsNothing);

    sync.state = state(phase: SyncPhase.downloading, progress: _downloading);
    await tester.pump();
    await tester.pump(SyncTransferRow.patience);
    await tester.pump(const Duration(seconds: 1));
    expect(_share(tester, 'sync-transfer'), 0.4);
    expectHittable(tester, key('sync-transfer'));

    // What follows it in the same sync keeps the row.
    sync.state = state(phase: SyncPhase.merging);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(key('sync-transfer'), findsOneWidget);
    expect(_share(tester, 'sync-transfer'), isNull);

    await tester.tap(key('sync-transfer'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(key('sync-panel'), findsOneWidget);

    sync.state = state(lastSync: DateTime.now());
    await tester.pumpAndSettle();
    expect(key('sync-transfer'), findsNothing);
    await closeApp(tester);
  });
}

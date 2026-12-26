import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';
import 'package:sync/sync.dart';

import '../bootstrap/support.dart';
import 'fake_sync.dart';

// Recently Deleted, a page of the sync panel.

DeletedFile deleted(String path, String? device) => DeletedFile(
  path,
  CommitSummary(
    id: GitId('c' * 40),
    summary: 'Delete',
    message: 'Delete',
    date: DateTime.now().subtract(const Duration(hours: 2)),
    authorName: 'Octo',
    device: device,
    parentCount: 1,
  ),
  GitId('d' * 40),
);

Future<FakeSync> openDeleted(WidgetTester tester, List<DeletedFile> files) async {
  final sync = FakeSync(state())..deleted.addAll(files);
  await pumpNoteDuo(
    tester,
    FakeVaultHost(),
    MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
    sync: sync,
  );
  for (final k in ['git-sync-status', 'sync-history', 'sync-recently-deleted']) {
    await tester.ensureVisible(key(k));
    await tester.tap(key(k));
    await tester.pumpAndSettle();
  }
  return sync;
}

void main() {
  testWidgets('when and where each was deleted; Restore says where it went', (tester) async {
    final sync = await openDeleted(tester, [deleted('Plans.md', 'iPad'), deleted('Old/Ideas.md', null)]);
    sync.restoredAt['Old/Ideas.md'] = 'Old/Ideas (restored).md';
    expect(find.text('Deleted 2 hours ago on iPad'), findsOneWidget);
    expect(find.text('Deleted 2 hours ago on Octo'), findsOneWidget, reason: 'no device: the author');

    await tester.tap(key('deleted-restore-Plans.md'));
    await tester.pumpAndSettle();
    expect(find.text('Restored'), findsOneWidget);
    expect(key('deleted-restore-Plans.md'), findsNothing);
    await tester.tap(key('deleted-restore-Old/Ideas.md'));
    await tester.pumpAndSettle();
    expect(find.text('Restored as “Old/Ideas (restored).md”'), findsOneWidget);
    expect(sync.calls, ['undelete Plans.md', 'undelete Old/Ideas.md']);

    await tester.tap(key('panel-back'));
    await tester.pumpAndSettle();
    expect(key('sync-history-page'), findsOneWidget, reason: 'back to History');
    await closeApp(tester);
  });

  testWidgets('nothing deleted', (tester) async {
    await openDeleted(tester, const []);
    expect(find.text('Nothing was deleted recently'), findsOneWidget);
    await closeApp(tester);
  });
}

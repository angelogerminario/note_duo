// A git vault's files this computer's disk can't hold (internal 1332): said in the sync panel.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';
import 'package:sync/sync.dart';

import '../bootstrap/support.dart';
import 'fake_sync.dart';

void main() {
  testWidgets('the sync panel lists the files not on this device', (tester) async {
    await pumpNoteDuo(
      tester,
      FakeVaultHost(),
      MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      sync: FakeSync(const SyncState(settings: settings, leftOut: ['Notes/Why?.md', 'con.md'])),
    );
    await tester.tap(key('git-sync-status'));
    await tester.pumpAndSettle();
    expect(find.text('Notes/Why?.md', skipOffstage: false), findsOneWidget);
    expect(find.text('con.md', skipOffstage: false), findsOneWidget);
  });
}

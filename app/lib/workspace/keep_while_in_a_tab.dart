import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show KeepAliveLink;
import 'package:vault/vault.dart';

import 'workspace_provider.dart';

/// Keeps an auto-disposed provider of the page at [path] (an open note, an open canvas) while
/// a tab's current page is that file, on either side, also when that tab isn't the one on
/// screen (only each side's active tab's page is built).
void keepWhileInATab(Ref ref, VaultPath path) {
  KeepAliveLink? link;
  ref.listen(
    workspaceProvider.select((w) => w.value?.allTabs.any((t) => t.destination.path == path) ?? false),
    (_, inATab) {
      if (inATab && link == null) {
        link = ref.keepAlive();
      } else if (!inATab) {
        link?.close();
        link = null;
      }
    },
    fireImmediately: true,
  );
}

/// Whether [change] is about the file at [path] (or the whole vault must be read again).
bool vaultChangeTouches(VaultChange change, VaultPath path) => switch (change) {
  VaultCreated(path: final p) || VaultModified(path: final p) || VaultDeleted(path: final p) => p == path,
  VaultMoved(:final from, :final to) => from == path || to == path,
  VaultRescanNeeded() => true,
};

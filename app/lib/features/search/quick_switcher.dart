import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../editor/editor.dart';
import '../../planner_data/planner_data.dart' show hiddenNotesProvider;
import '../../services/services.dart';
import '../../workspace/workspace.dart';
import 'vault_search.dart';

/// ⌘O, "Find or create a note". An empty query lists the recent notes; a query lists the best names,
/// then the notes whose text has it ([VaultSearch]), each kind on its own under its button; then
/// offers to create a note titled with the query when none has that exact title and [onCreate] is
/// given (a writable vault). A row opens in the active tab, in a new one with ⌘ held, on the other
/// side with ⌥; ↵ takes the active row (the first, or the one ↑ ↓ moved to). With [onPick] (a canvas
/// adding a note card) a row is handed back instead. With room the active row's file shows beside
/// the rows ([FileLook]).
Future<void> showQuickSwitcher(
  BuildContext context,
  WidgetRef ref, {
  Future<void> Function(String title)? onCreate,
  void Function(VaultPath path)? onPick,
  CommandDialogHold? hold,
}) async {
  final session = ref.read(openVaultProvider).value;
  if (session == null) return;
  final workspace = ref.read(workspaceProvider.notifier);
  final search = VaultSearch(
    context,
    session,
    items: () => ref.read(vaultItemsProvider.future),
    hidden: ref.read(hiddenNotesProvider),
    open:
        onPick ??
        (path) {
          final page = Destination.open(path, path.kind);
          if (HardwareKeyboard.instance.isAltPressed) return workspace.openBeside(page);
          workspace.open(page, newTab: isMainKeyPressed);
        },
  );

  Stream<List<CommandGroup>> results(String query) async* {
    final q = query.trim();
    if (q.isEmpty) {
      yield await search.recent();
      return;
    }
    final names = await search.names(q);
    yield [search.nameGroup(names, q)];
    yield [await search.textGroup(q, names)];
    final lower = q.toLowerCase();
    if (onCreate != null && !names.any((n) => n.title.toLowerCase() == lower)) {
      yield [
        (
          label: null,
          entries: [
            CommandEntry(
              key: const Key('quick-switcher-create'),
              icon: AppIcons.note,
              title: Text('Create “$q”', maxLines: 1, overflow: TextOverflow.ellipsis),
              onPress: () => onCreate(q),
            ),
          ],
        ),
      ];
    }
  }

  // The list of files is kept while the dialog is open: read once, not at each letter.
  final files = ref.listenManual(vaultItemsProvider, (_, _) {});
  try {
    await showCommandDialog(
      context: context,
      title: onPick != null ? 'Add a Note' : 'Search',
      hint: onPick != null ? 'Find a note' : 'Find or create a note',
      results: results,
      filters: vaultFilters,
      hold: hold,
      beside: (_, about) => FileLook(path: about is VaultPath ? about : null),
    );
  } finally {
    files.close();
  }
}

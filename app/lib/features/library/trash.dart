import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../services/services.dart';
import '../../workspace/workspace.dart';
import 'pins.dart';

// Deleting as the user sees it: to the trash at once with an Undo, a folder with files in it asked
// about first; the Trash row under Files; putting back.

/// Moves [path] to the vault's trash and says so, with Undo. A folder that has files asks first
/// and says how many. Whether it went. [onRestored]: after an Undo, with where it is.
Future<bool> moveToTrash(
  BuildContext context,
  WidgetRef ref,
  VaultPath path, {
  ValueChanged<VaultPath>? onRestored,
}) async {
  final actions = ref.read(noteActionsProvider);
  if (actions == null) return false;
  // Read now: the row that asked is gone once the item is.
  final pins = ref.read(pinsProvider.notifier);
  final pinned = ref.read(pinsProvider).value;
  final notices = Notices.of(context);
  final items = ref.read(vaultItemsProvider).value ?? const [];
  final inside = filesIn(items, path);
  if (inside.files > 0 && !await _confirmFolder(context, path, inside)) return false;
  final VaultPath inTrash;
  try {
    inTrash = await actions.trash(path);
  } on Object catch (e) {
    notices.say(describeFileError(e), icon: AppIcons.warning, key: const Key('trash-error'));
    return false;
  }
  notices.undo(
    '“${itemTitle(path)}” is in the trash',
    icon: AppIcons.delete,
    key: const Key('trash-notice'),
    onUndo: () async {
      try {
        final back = await actions.restore(inTrash);
        if (pinned != null) await pins.putBack(pinned, path, back.path);
        onRestored?.call(back.path);
        if (back.path != path) notices.say(restoredWords(back));
      } on Object catch (e) {
        notices.say(describeFileError(e), icon: AppIcons.warning);
      }
    },
  );
  await pins.dropTrashed(path);
  return true;
}

/// How many notes, and files of any kind, are in [folder], as the library lists them; none in a
/// file.
({int notes, int files}) filesIn(List<VaultItem> items, VaultPath folder) {
  var notes = 0, files = 0;
  for (final item in items) {
    if (item.isFolder || item.path == folder || !item.path.isWithin(folder)) continue;
    files++;
    if (item.kind == VaultItemKind.note) notes++;
  }
  return (notes: notes, files: files);
}

/// How many notes are [inside] a folder; with none, how many files.
int countOf(({int notes, int files}) inside) => inside.notes > 0 ? inside.notes : inside.files;

/// "6 notes", "1 note"; without notes "3 files".
String countWords(({int notes, int files}) inside) {
  final n = countOf(inside), word = inside.notes > 0 ? 'note' : 'file';
  return '$n $word${n == 1 ? '' : 's'}';
}

Future<bool> _confirmFolder(BuildContext context, VaultPath path, ({int notes, int files}) inside) async {
  final yes = await showAppDialog<bool>(
    context: context,
    builder: (dialog) => AppDialog(
      key: const Key('trash-dialog'),
      title: Text('Move “${itemTitle(path)}” to the trash?'),
      body: Text('This also moves the ${countWords(inside)} in it. You can restore it from Trash.'),
      actions: [
        const DialogButton.cancel(),
        DialogButton(
          key: const Key('trash-confirm'),
          label: 'Move to Trash',
          destructive: true,
          onPress: () => Navigator.of(dialog).pop(true),
        ),
      ],
    ),
  );
  return yes ?? false;
}

/// Where something put back went: "“Packing” is back in Travel".
String restoredWords(RestoredItem back) {
  final title = itemTitle(back.path);
  if (back.from == null) return '“$title” was restored to the vault root';
  final parent = back.path.parent ?? VaultPath.root;
  final where = parent.isRoot ? 'to the vault root' : 'to ${parent.name}';
  return back.path == back.from
      ? '“$title” was restored $where'
      : '“$title” was restored $where with a new name because “${itemTitle(back.from!)}” is taken';
}

/// What is in the open vault's trash, the latest deleted first; listed again as files come and go.
final trashedProvider = StreamProvider.autoDispose<List<TrashedItem>>((ref) {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  if (session == null) return Stream.value(const []);
  return _watchTrash(ref, session.vault);
});

Stream<List<TrashedItem>> _watchTrash(Ref ref, Vault vault) {
  final out = StreamController<List<TrashedItem>>();
  Timer? soon;
  Future<void> list() async {
    try {
      final items = await vault.trashed();
      if (!out.isClosed) out.add(items);
    } on Object catch (e, stack) {
      if (!out.isClosed) out.addError(e, stack);
    }
  }

  final changes = vault.changes.listen((change) {
    if (change is VaultModified) return;
    // One listing for a folder's many changes.
    soon?.cancel();
    soon = Timer(const Duration(milliseconds: 100), list);
  });
  ref.onDispose(() {
    soon?.cancel();
    unawaited(changes.cancel());
    unawaited(out.close());
  });
  unawaited(list());
  return out.stream;
}

/// The Trash, the last row under Files: opens its page. [folded]: gone with the files' rows.
class TrashRowSliver extends ConsumerWidget {
  const TrashRowSliver({super.key, this.selected = false, this.folded = false, this.ruled = false});

  /// Whether the active tab shows the Trash.
  final bool selected, folded;

  /// A line over it ([SidebarRowSlot.ruled]).
  final bool ruled;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SliverToBoxAdapter(
    child: MorphPresence(
      visible: !folded,
      makesRoom: true,
      child: MorphItem(
        index: 0,
        child: SidebarRowSlot(
          ruled: ruled,
          child: FSidebarItem(
            key: const Key('sidebar-trash'),
            selected: selected,
            icon: Icon(AppIcons.delete, color: selected ? null : context.theme.colors.mutedForeground),
            label: const Text('Trash'),
            onPress: () => ref.read(workspaceProvider.notifier).open(const TrashDestination()),
          ),
        ),
      ),
    ),
  );
}

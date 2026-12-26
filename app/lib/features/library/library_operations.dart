import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../services/services.dart';
import '../../workspace/workspace.dart';
import 'file_tree.dart';
import 'library_state.dart';

// The library's file operations as the user sees them: the rename dialog, the Move To
// panel, the error alert, and the "new" commands that open what they made.

/// Runs [work] with the open vault's [NoteActions]; a failure shows in an alert. The result,
/// or null when it failed or no vault is open.
Future<T?> runFileAction<T>(
  BuildContext context,
  WidgetRef ref,
  Future<T> Function(NoteActions actions) work,
) async {
  final actions = ref.read(noteActionsProvider);
  if (actions == null) return null;
  try {
    return await work(actions);
  } on Object catch (e) {
    if (context.mounted) showFileError(context, describeFileError(e));
    return null;
  }
}

void showFileError(BuildContext context, String message) =>
    showMessage(context, key: const Key('file-error'), title: 'Couldn’t complete that', message: message);

/// A new note in [folder] (the new-note folder by default), opened in the active tab or, with
/// [newTab], in a new one (the phone's tabs overview). Without a [title]: "Untitled", its name
/// field focused with the name selected, to be typed (internal 1167).
Future<void> newNote(
  BuildContext context,
  WidgetRef ref, {
  VaultPath? folder,
  String? title,
  String body = '',
  bool newTab = false,
}) async {
  final path = await runFileAction(
    context,
    ref,
    (a) => a.createNote(folder: folder, title: title ?? 'Untitled', body: body),
  );
  if (path == null) return;
  if (title == null) ref.read(nameEditProvider.notifier).ask(path);
  _open(ref, path, newTab: newTab);
}

/// A new note of [kind] in [folder] (the new-note folder by default): a deck of flashcards, a Kanban
/// board, opened on its own page in the active tab.
Future<void> newOfKind(BuildContext context, WidgetRef ref, NoteKind kind, {VaultPath? folder}) =>
    newNote(context, ref, folder: folder, title: kind.label, body: kind.newText);

/// A new canvas in [folder] (the new-note folder by default), opened in the active tab;
/// [paper]: a paper canvas (New Paper).
Future<void> newCanvas(BuildContext context, WidgetRef ref, {VaultPath? folder, bool paper = false}) async {
  final path = await runFileAction(context, ref, (a) => a.createCanvas(folder: folder, paper: paper));
  if (path != null) _open(ref, path);
}

/// A new folder in [parent], shown open in the tree, then the rename dialog for its name.
Future<void> newFolder(BuildContext context, WidgetRef ref, VaultPath parent) async {
  final path = await runFileAction(context, ref, (a) => a.createFolder(parent));
  if (path == null) return;
  final expanded = ref.read(expandedFoldersProvider.notifier)..reveal(path);
  if (!parent.isRoot) expanded.setExpanded(parent, true);
  if (context.mounted) showRenameDialog(context, ref, path);
}

void _open(WidgetRef ref, VaultPath path, {bool newTab = false}) {
  ref.read(expandedFoldersProvider.notifier).reveal(path);
  ref.read(workspaceProvider.notifier).open(Destination.open(path, path.kind), newTab: newTab);
}

/// Renames [path] (a file keeps its extension); links to it are rewritten.
void showRenameDialog(BuildContext context, WidgetRef ref, VaultPath path) {
  showAppDialog<void>(
    context: context,
    builder: (_) => _RenameDialog(
      path: path,
      onRename: (name) => runFileAction(context, ref, (a) => a.rename(path, name)),
    ),
  );
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.path, required this.onRename});

  final VaultPath path;
  final void Function(String name) onRename;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _name = () {
    final name = widget.path.kind == VaultItemKind.folder ? widget.path.name : widget.path.stem;
    return TextEditingController(text: name)
      ..selection = TextSelection(baseOffset: 0, extentOffset: name.length);
  }();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() {
    Navigator.of(context).pop();
    widget.onRename(_name.text);
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    key: const Key('rename-dialog'),
    title: const Text('Rename'),
    body: FTextField(
      key: const Key('rename-field'),
      control: .managed(controller: _name),
      autofocus: true,
      hint: 'Name',
      description: const Text('Links to it are updated automatically.'),
      textInputAction: TextInputAction.done,
      onSubmit: (_) => _done(),
    ),
    actions: [
      const DialogButton.cancel(),
      DialogButton(key: const Key('rename-confirm'), label: 'Rename', primary: true, onPress: _done),
    ],
  );
}

/// The folders [path] can move into, in a panel; picking one moves it there.
void showMoveTo(BuildContext context, WidgetRef ref, VaultPath path) {
  final items = ref.read(vaultItemsProvider).value ?? const <VaultItem>[];
  openFolderPicker(
    context,
    title: 'Move To',
    folders: moveTargets(items, path),
    looks: ref.read(folderLooksProvider).value ?? const {},
    current: path.parent ?? VaultPath.root,
    onPick: (folder) => runFileAction(context, ref, (a) => a.moveInto(path, folder)),
  );
}

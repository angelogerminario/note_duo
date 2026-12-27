import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

import 'open_vault.dart';
import 'vault_session.dart';
import 'vault_settings.dart';

/// The open vault's file operations; null while no vault is open. The tabs, the pins and the index
/// follow the vault's change events themselves, so an operation here only touches the files.
final noteActionsProvider = Provider.autoDispose<NoteActions?>((ref) {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  final config = ref.watch(vaultConfigProvider);
  return session == null ? null : NoteActions(session, config: config);
});

/// The vault is read-only (a picked folder the system doesn't let the app write in): nothing is
/// written.
final class VaultReadOnly implements Exception {
  const VaultReadOnly();

  @override
  String toString() => 'VaultReadOnly';
}

/// Creates, renames, moves, copies and trashes the open vault's files. Renames and moves
/// rewrite the links to what moved; new names are cleaned and made unique. Every write fails (its
/// future, never a throw) with [VaultReadOnly] in a read-only vault, before touching anything.
final class NoteActions {
  NoteActions(this.session, {VaultConfig? config})
    : config = config ?? session.config,
      _notes = NoteService(session.vault, session.index, indexer: session.indexer);

  final VaultSession session;

  /// The vault's settings as last saved (Settings → Folders).
  final VaultConfig config;
  final NoteService _notes;

  Vault get _vault => session.vault;

  bool get canWrite => !session.readOnly;

  void _checkWritable() {
    if (session.readOnly) throw const VaultReadOnly();
  }

  /// Where new notes go when no folder is given (`newNoteFolder` in `vault.json`).
  VaultPath get newNoteFolder => VaultPath.tryParse(config.newNoteFolder) ?? VaultPath.root;

  /// A new note `<title>.md` in [folder] (the new-note folder by default).
  Future<VaultPath> createNote({VaultPath? folder, String title = 'Untitled', String body = ''}) async {
    _checkWritable();
    return _notes.createNote(folder ?? newNoteFolder, title: title, body: body);
  }

  /// A new, empty canvas in [folder] (the new-note folder by default). [paper]: a paper canvas
  /// (CANVAS.md §4 "Paper"), one A4 page, lined, named "Paper" unless [name] is given.
  Future<VaultPath> createCanvas({VaultPath? folder, String? name, bool paper = false}) async {
    _checkWritable();
    final doc = paper ? CanvasDoc(paper: CanvasPaper().withStyle(PaperStyle.lined)) : CanvasDoc();
    final title = name ?? (paper ? 'Paper' : 'Canvas');
    return _notes.createFile(folder ?? newNoteFolder, title, 'canvas', encodeText(doc.encode()));
  }

  Future<VaultPath> createFolder(VaultPath parent, {String name = 'New folder'}) async {
    _checkWritable();
    return _notes.createFolder(parent, name);
  }

  /// Renames [path] in its folder; a file keeps its extension. The new path.
  Future<VaultPath> rename(VaultPath path, String newName) async {
    _checkWritable();
    final clean = cleanFileName(newName);
    if (clean.isEmpty) throw VaultInvalidName(newName);
    final ext = path.extension;
    final name = (path.kind == VaultItemKind.folder || ext.isEmpty) ? clean : '$clean.$ext';
    return _move(path, (path.parent ?? VaultPath.root).child(name));
  }

  /// Moves [path] into [folder], keeping its name. The new path.
  Future<VaultPath> moveInto(VaultPath path, VaultPath folder) async {
    _checkWritable();
    return _move(path, folder.child(path.name));
  }

  /// Moves [from] to [to] (a new folder, a new name: an event note renamed into another
  /// calendar), the links following. [to] as given: free and clean already. The new path.
  Future<VaultPath> moveTo(VaultPath from, VaultPath to) async {
    _checkWritable();
    return _move(from, to);
  }

  /// Whether [path] can go into [folder]: not into itself or its own folder.
  static bool canMoveInto(VaultPath path, VaultPath folder) =>
      !folder.isWithin(path) && (path.parent ?? VaultPath.root) != folder;

  Future<VaultPath> _move(VaultPath from, VaultPath? to) async {
    if (to == null) throw VaultInvalidName(from.name);
    if (to.value == from.value) return from;
    await _notes.rename(from, to);
    return to;
  }

  /// A copy of the file at [path] next to it (`<name> copy.<ext>`).
  Future<VaultPath> duplicate(VaultPath path) async {
    _checkWritable();
    return _notes.duplicate(path);
  }

  /// Sets [folder]'s icon and colour; an empty look puts back the plain folder.
  Future<void> setFolderLook(VaultPath folder, FolderLook look) async {
    _checkWritable();
    await _vault.setFolderLook(folder, look);
  }

  /// Moves [path] to the vault's `.trash/` folder, what is still being typed in it written first.
  /// Where it is there ([restore] takes that).
  Future<VaultPath> trash(VaultPath path) async {
    _checkWritable();
    await session.saveAll();
    return _vault.trash(path);
  }

  /// Puts what [trash] moved away back where it was ([Vault]'s `restore`: never over anything).
  Future<RestoredItem> restore(VaultPath inTrash) async {
    _checkWritable();
    return _vault.restore(inTrash);
  }

  /// Deletes [items] of the trash for good ([Vault]'s `emptyTrash`).
  Future<void> emptyTrash(List<VaultPath> items) async {
    _checkWritable();
    await _vault.emptyTrash(items);
  }

  /// Where files pasted or dropped into [file] go (`attachmentFolder` in `vault.json`): by default
  /// an `attachments` folder next to it (internal 1227).
  VaultPath attachmentFolderFor(VaultPath? file) => config.attachmentFolderFor(file);

  /// Files pasted or dropped into [beside] (a note, a canvas), saved in its attachment folder
  /// (made when missing) under clean, unique names; the new paths.
  Future<List<VaultPath>> saveAttachments(List<ImportedFile> files, {required VaultPath? beside}) async {
    _checkWritable();
    final folder = attachmentFolderFor(beside);
    await _vault.createFolder(folder);
    return _vault.importFiles(files, folder);
  }

  /// As [saveAttachments], one file at a time: what failed is in the result.
  Future<ImportResult> attachIncoming(List<OutsideFile> files, {required VaultPath? beside}) async {
    _checkWritable();
    final folder = attachmentFolderFor(beside);
    await _vault.createFolder(folder);
    return _vault.bringIn(files, folder);
  }

  /// Files dropped on [folder], copied into it one at a time: what failed is in the result.
  Future<ImportResult> bringIn(List<OutsideFile> files, VaultPath folder) async {
    _checkWritable();
    return _vault.bringIn(files, folder);
  }

  /// Files from outside the app (picked, scanned) copied into [folder]; the new paths.
  Future<List<VaultPath>> importFiles(List<ImportedFile> files, VaultPath folder) async {
    _checkWritable();
    return _vault.importFiles(files, folder);
  }
}

/// Why a file operation failed, in words for the user.
String describeFileError(Object error) => switch (error) {
  VaultReadOnly() => 'This vault is read-only.',
  VaultNotFound(:final path) => '“${path.name}” no longer exists.',
  VaultAlreadyExists(:final path) => '“${path.name}” already exists.',
  _ => describeVaultError(error),
};

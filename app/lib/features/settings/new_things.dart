import 'dart:async';

import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../services/services.dart';

/// What Settings says where: a kind of new thing, its value in `.noteduo/vault.json`
/// (FILE_FORMATS.md) and how to change it. [besideNote]: whether it can go next to each note (a
/// path starting with `./`: attachments only).
enum NewThing {
  notes('Notes', AppIcons.note),
  attachments('Attachments', FLucideIcons.paperclip, besideNote: true),
  drawings('Drawings', AppIcons.drawing);

  const NewThing(this.title, this.icon, {this.besideNote = false});

  final String title;
  final IconData icon;
  final bool besideNote;

  /// Next to each note: an `attachments` folder there, the format's default.
  static const beside = './attachments';

  String of(VaultConfig config) => switch (this) {
    notes => config.newNoteFolder,
    attachments => config.attachmentFolder,
    drawings => config.drawingFolder,
  };

  VaultConfig set(VaultConfig config, String path) => switch (this) {
    notes => config.withFolders(newNoteFolder: path),
    attachments => config.withFolders(attachmentFolder: path),
    drawings => config.withFolders(drawingFolder: path),
  };
}

/// A stored folder in plain words: `''` is the vault's root, `./attachments` next to each note,
/// `./x` the same in a folder x, `./` the note's own folder; any other is the path itself.
String newThingPlace(String path) {
  if (path.isEmpty) return 'Vault root';
  if (path == NewThing.beside) return 'Next to each note';
  if (path == '.' || path == './') return 'In each note’s folder';
  if (path.startsWith('./')) return 'Next to each note, in ${path.substring(2)}';
  return path;
}

/// Where New Things Go: a row each for notes, attachments and drawings, its place in words; a tap
/// asks for another: the vault's root, next to each note, one of its folders, or a path typed. Kept
/// in the vault's `.noteduo/vault.json`; a read-only vault shows its places and changes nothing.
class NewThingsSection extends ConsumerStatefulWidget {
  const NewThingsSection({super.key});

  @override
  ConsumerState<NewThingsSection> createState() => _NewThingsSectionState();
}

class _NewThingsSectionState extends ConsumerState<NewThingsSection> {
  String? _error;

  Future<void> _save(NewThing thing, String path) async {
    String? error;
    try {
      await ref.read(vaultConfigProvider.notifier).change((c) => thing.set(c, path));
    } on VaultReadOnly {
      error = 'This vault is read-only.';
    } on Object catch (e) {
      error = '$e';
    }
    if (mounted && error != _error) setState(() => _error = error);
  }

  void _pickFolder(NewThing thing, String now) {
    final items = ref.read(vaultItemsProvider).value ?? const <VaultItem>[];
    openFolderPicker(
      context,
      title: '${thing.title} Folder',
      folders: [
        VaultPath.root,
        ...([
          for (final item in items)
            if (item.isFolder) item.path,
        ]..sort()),
      ],
      looks: ref.read(folderLooksProvider).value ?? const {},
      current: now.startsWith('.') ? null : VaultPath.tryParse(now),
      onPick: (folder) => unawaited(_save(thing, folder.value)),
    );
  }

  Future<void> _type(NewThing thing, String now) async {
    final typed = await showAppDialog<String>(
      context: context,
      builder: (_) => _PathDialog(thing: thing, path: now),
    );
    if (typed != null && mounted) await _save(thing, typed);
  }

  /// The ways to say where [thing] goes, the one it has now checked. The last two always work, so
  /// a folder of the vault, or a path typed, has its check on the one that leads back to it.
  List<FItemGroupMixin> _choices(NewThing thing, String now) {
    final id = 'folder-${thing.name}';
    final beside = thing.besideNote && now == NewThing.beside;
    final typed = now.startsWith('.') && !beside;
    return [
      FItemGroup(
        children: [
          MenuAction(
            key: Key('$id-root'),
            icon: AppIcons.vault,
            title: 'Vault Root',
            checked: now.isEmpty,
            onPress: () => unawaited(_save(thing, '')),
          ),
          if (thing.besideNote)
            MenuAction(
              key: Key('$id-beside'),
              icon: AppIcons.note,
              title: 'Next to Each Note',
              subtitle: 'An attachments folder',
              checked: beside,
              onPress: () => unawaited(_save(thing, NewThing.beside)),
            ),
          MenuAction(
            key: Key('$id-pick'),
            icon: AppIcons.folder,
            title: 'A Folder…',
            checked: now.isNotEmpty && !beside && !typed,
            onPress: () => _pickFolder(thing, now),
          ),
        ],
      ),
      FItemGroup(
        children: [
          MenuAction(
            key: Key('$id-type'),
            icon: FLucideIcons.textCursorInput,
            title: 'Type a Path…',
            checked: typed,
            onPress: () => unawaited(_type(thing, now)),
          ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(vaultConfigProvider);
    final readOnly = ref.watch(openVaultProvider.select((s) => s.value?.readOnly ?? true));
    // Kept listed while the rows show: the folder picker has them at once.
    ref.watch(vaultItemsProvider.select((_) => null));
    if (config == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.gap * 1.5,
      children: [
        if (readOnly)
          const FAlert(
            key: Key('folders-read-only'),
            icon: Icon(AppIcons.encrypted),
            title: Text('Read-only vault'),
            subtitle: Text('You can’t change these settings because the vault is read-only.'),
          ),
        SettingsSection(
          title: 'New File Locations',
          footer: 'Synced with this vault',
          children: [
            for (final thing in NewThing.values)
              _ThingRow(
                key: Key('folder-${thing.name}'),
                thing: thing,
                place: newThingPlace(thing.of(config)),
                choices: readOnly ? null : () => _choices(thing, thing.of(config)),
              ),
          ],
        ),
        if (_error case final error?) ErrorAlert(title: 'Couldn’t save the folders', message: error),
      ],
    );
  }
}

/// A new thing and its place; its choices in a menu ([choices] null: they can't be changed).
class _ThingRow extends StatelessWidget with FTileMixin {
  const _ThingRow({super.key, required this.thing, required this.place, required this.choices});

  final NewThing thing;
  final String place;
  final List<FItemGroupMixin> Function()? choices;

  @override
  Widget build(BuildContext context) => SettingsLink(
    icon: thing.icon,
    title: thing.title,
    value: place,
    opensMenu: true,
    onPressed: switch (choices) {
      final choices? => () => showMenuOverlay(
        context: context,
        key: Key('folder-${thing.name}-menu'),
        menu: choices(),
      ).ignore(),
      null => null,
    },
  );
}

/// Any path, as the file keeps it: the way to a folder that isn't there yet.
class _PathDialog extends StatefulWidget {
  const _PathDialog({required this.thing, required this.path});

  final NewThing thing;
  final String path;

  @override
  State<_PathDialog> createState() => _PathDialogState();
}

class _PathDialogState extends State<_PathDialog> {
  late final _text = TextEditingController(text: widget.path);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop(_text.text);

  @override
  Widget build(BuildContext context) => AppDialog(
    title: Text('${widget.thing.title} Folder'),
    body: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.gap,
      children: [
        Text(
          widget.thing.besideNote
              ? 'Path from the vault’s root. Start with ./ for a folder next to each note.'
              : 'Path from the vault’s root. Created when needed.',
        ),
        FTextField(
          key: const Key('folder-path'),
          control: .managed(controller: _text),
          autofocus: true,
          hint: 'Vault root',
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          onSubmit: (_) => _done(),
        ),
      ],
    ),
    actions: [
      const DialogButton.cancel(),
      DialogButton(key: const Key('folder-path-done'), label: 'Done', primary: true, onPress: _done),
    ],
  );
}

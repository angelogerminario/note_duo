import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../editor/note_links.dart';
import '../../pdf/pdf_preview.dart';
import '../../platform/incoming_files.dart';
import '../../services/services.dart';
import '../../workspace/workspace.dart';
import 'library_operations.dart';
import 'library_state.dart';

/// Where a link to the files saved goes.
enum IncomingLink {
  none('None'),
  today('Today’s'),

  /// The note in the tab on show.
  open('');

  const IncomingLink(this.label);

  final String label;
}

/// The folder and the link last chosen.
final incomingFolderPreference = Preference<String?>('incoming.folder', Saved.text);
final incomingLinkPreference = Preference<IncomingLink>(
  'incoming.link',
  (saved) => saved == IncomingLink.none.name ? IncomingLink.none : IncomingLink.today,
  encode: Saved.name,
);

/// Asks where [files] another app gave go: a vault, a folder of it, a link in a note. Saved or
/// not wanted, they leave the queue; another vault picked, it opens and they wait there.
Future<void> showSaveIncoming(BuildContext context, WidgetRef ref, List<IncomingFile> files) async {
  final queue = ref.read(incomingFilesProvider.notifier), vaults = ref.read(openVaultProvider.notifier);
  while (true) {
    if (!context.mounted) return;
    final other = await openPanel<VaultRecord>(
      context,
      title: 'Save to Note Duo',
      (_) => _SaveIncoming(files: files),
    );
    if (other == null) return queue.done(files);
    try {
      return await vaults.open(other);
    } on Object catch (error) {
      // It can't be opened: this one stays, and asks again.
      if (!context.mounted) return;
      await showMessage(
        context,
        key: const Key('file-error'),
        title: 'Couldn’t open “${other.name}”',
        message: describeVaultError(error),
      );
    }
  }
}

class _SaveIncoming extends ConsumerStatefulWidget {
  const _SaveIncoming({required this.files});

  final List<IncomingFile> files;

  @override
  ConsumerState<_SaveIncoming> createState() => _SaveIncomingState();
}

class _SaveIncomingState extends ConsumerState<_SaveIncoming> {
  VaultPath? _folder;
  IncomingLink? _link;
  bool _saving = false;
  String? _error;

  List<VaultPath> get _folders => [
    VaultPath.root,
    ...([
      for (final item in ref.read(vaultItemsProvider).value ?? const <VaultItem>[])
        if (item.isFolder) item.path,
    ]..sort()),
  ];

  /// The one picked here, else the last time's if this vault has it, else the root.
  VaultPath get _target {
    if (_folder case final folder?) return folder;
    final last = VaultPath.tryParse(ref.watch(incomingFolderPreference.provider) ?? '');
    ref.watch(vaultItemsProvider);
    return last != null && _folders.contains(last) ? last : VaultPath.root;
  }

  VaultPath? get _openNote => switch (ref.watch(workspaceProvider).value?.activeTab.destination) {
    NoteDestination(:final path) => path,
    _ => null,
  };

  Future<void> _save(VaultPath folder, IncomingLink link, VaultPath? openNote) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final actions = ref.read(noteActionsProvider);
    if (_saving || actions == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final port = ref.read(incomingFilesPortProvider);
    final preferences = ref.read(devicePreferencesProvider.notifier);
    final expanded = ref.read(expandedFoldersProvider.notifier);
    final workspace = ref.read(workspaceProvider.notifier);
    final navigator = Navigator.of(context);
    final List<VaultPath> saved;
    try {
      saved = await actions.importFiles([
        for (final f in widget.files) (relativePath: f.name, bytes: await port.read(f)),
      ], folder);
    } on Object catch (error) {
      if (!mounted) return;
      return setState(() {
        _saving = false;
        _error = error is FileSystemException ? 'The file couldn’t be read.' : describeFileError(error);
      });
    }
    unawaited(preferences.set(incomingFolderPreference, folder.value));
    if (link != IncomingLink.open) unawaited(preferences.set(incomingLinkPreference, link));
    saved.forEach(expanded.reveal);
    final note = switch (link) {
      IncomingLink.none => null,
      IncomingLink.today => actions.config.dailyNoteOf(DateTime.now()),
      IncomingLink.open => openNote,
    };
    String? unlinked;
    if (note != null) {
      try {
        await linkFilesIn(container, note, saved);
      } on Object catch (error) {
        unlinked = 'Saved, but not linked in “${note.stem}”. ${describeFileError(error)}';
      }
    }
    // The sheet may have been swept away while it saved: the files are in all the same.
    if (saved.length == 1) workspace.open(Destination.open(saved.single, saved.single.kind));
    if (!mounted) return;
    final below = navigator.context;
    navigator.pop();
    if (unlinked != null && below.mounted) showFileError(below, unlinked);
  }

  void _pickFolder(VaultPath now) => openFolderPicker(
    context,
    title: 'Save In',
    folders: _folders,
    looks: ref.read(folderLooksProvider).value ?? const {},
    current: now,
    onPick: (folder) {
      if (mounted) setState(() => _folder = folder);
    },
  );

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final vaults = ref.watch(vaultRegistryProvider).value?.vaults ?? const <VaultRecord>[];
    final open = ref.watch(openVaultIdProvider);
    final here = vaults.where((v) => v.id == open).firstOrNull;
    final canWrite = ref.watch(noteActionsProvider.select((a) => a?.canWrite ?? false));
    final folder = _target, note = _openNote;
    final kept = ref.watch(incomingLinkPreference.provider);
    final link = _link == IncomingLink.open && note == null ? kept : _link ?? kept;
    return SingleChildScrollView(
      key: const Key('save-incoming'),
      padding: EdgeInsets.all(tokens.padding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: tokens.gap * 2,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PanelTitle(
                'Save to Note Duo',
                cancel: PanelAction(
                  'Cancel',
                  (_) => Navigator.of(context).pop(),
                  key: const Key('incoming-cancel'),
                ),
                done: PanelAction(
                  'Save',
                  canWrite && !_saving ? (_) => unawaited(_save(folder, link, note)) : null,
                  key: const Key('incoming-save'),
                ),
              ),
              _What(files: widget.files),
            ],
          ),
          if (_error case final error?)
            ErrorAlert(key: const Key('incoming-error'), title: 'Couldn’t save it', message: error),
          SettingsSection(
            footer: canWrite ? null : 'This vault is read-only. Choose another one.',
            children: [
              if (here != null)
                SettingsChoice<VaultRecord>(
                  id: 'incoming-vault',
                  icon: FLucideIcons.hardDrive,
                  title: 'Vault',
                  value: here,
                  values: vaults,
                  label: (v) => v.name,
                  itemId: (v) => v.id,
                  onChanged: _saving ? null : (v) => Navigator.of(context).pop(v),
                ),
              SettingsLink(
                key: const Key('incoming-folder'),
                icon: AppIcons.folder,
                title: 'Folder',
                value: folder.isRoot ? 'Vault root' : folder.name,
                onPressed: canWrite && !_saving ? () => _pickFolder(folder) : null,
              ),
              SettingsChoice<IncomingLink>(
                id: 'incoming-link',
                icon: AppIcons.link,
                title: 'Link in a note',
                value: link,
                values: [IncomingLink.none, IncomingLink.today, if (note != null) IncomingLink.open],
                label: (l) => l == IncomingLink.open ? note?.stem ?? '' : l.label,
                itemId: (l) => l.name,
                onChanged: canWrite && !_saving ? (l) => setState(() => _link = l) : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Adds a line with a link to each of [files] at the end of the note at [note], made when there is
/// none yet; through its open document when it has one.
Future<void> linkFilesIn(ProviderContainer container, VaultPath note, List<VaultPath> files) async {
  final session = container.read(openVaultProvider).value, actions = container.read(noteActionsProvider);
  if (session == null || actions == null) return;
  final links = WorkspaceLinks(container, note);
  final lines = [for (final file in files) '[[${await links.linkTextOf(file)}]]\n'].join();
  if (!await session.vault.exists(note)) {
    await actions.createNote(folder: note.parent ?? VaultPath.root, title: note.stem, body: lines);
    return;
  }
  final text = session.documents.openText(note) ?? await session.vault.readText(note);
  final end = text.contains('\r\n') ? '\r\n' : '\n';
  final gap = text.isEmpty || text.endsWith('\n') ? '' : end;
  final next = '$text$gap${lines.replaceAll('\n', end)}';
  if (!await session.documents.replaceOpenText(note, next)) await session.vault.writeText(note, next);
}

/// What came: a small picture of the first file, its name, its kind and size.
class _What extends ConsumerWidget {
  const _What({required this.files});

  final List<IncomingFile> files;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens, colors = context.theme.colors, first = files.first;
    final path = VaultPath.tryParse(first.name), kind = path?.kind ?? VaultItemKind.other;
    final pdf = kind == VaultItemKind.pdf ? ref.watch(pdfPreviewProvider(first.path)).value : null;
    final size = files.fold(0, (sum, f) => sum + f.size);
    final icon = Center(child: Icon(itemIcon(kind), color: colors.mutedForeground));
    final high = (76 * tokens.scaling * MediaQuery.devicePixelRatioOf(context)).round();
    return Row(
      spacing: tokens.gap * 2,
      children: [
        Container(
          width: 58 * tokens.scaling,
          height: 76 * tokens.scaling,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: colors.muted,
            borderRadius: BorderRadius.all(tokens.corner(6)),
            border: Border.all(color: colors.border),
          ),
          child: switch (kind) {
            VaultItemKind.pdf when pdf?.first != null => RawImage(image: pdf!.first, fit: BoxFit.cover),
            VaultItemKind.image => Image(
              image: CappedImage(FileImage(File(first.path)), height: high * 2),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => icon,
            ),
            _ => icon,
          },
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: tokens.gap / 2,
            children: [
              Text(
                files.length == 1 ? first.name : '${first.name} and ${files.length - 1} more',
                key: const Key('incoming-name'),
                style: context.text.lg.semiBold,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                [
                  if (files.length > 1)
                    '${files.length} files'
                  else if (path != null && path.extension.isNotEmpty)
                    path.extension.toUpperCase(),
                  if (files.length == 1 && pdf != null && pdf.pages > 0)
                    pdf.pages == 1 ? '1 page' : '${pdf.pages} pages',
                  fileSizeText(size),
                ].join(' · '),
                key: const Key('incoming-facts'),
                style: context.text.mutedSm,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

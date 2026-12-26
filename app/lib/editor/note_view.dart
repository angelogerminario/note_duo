import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../design/design.dart';
import '../design/save_problem_banner.dart';
import '../services/services.dart';
import '../workspace/page_find.dart';
import 'document/note_document.dart';
import 'document/note_document_provider.dart';
import 'editor_scope.dart';
import 'note_links.dart';
import 'note_mode.dart';
import 'view/note_editor.dart';
import 'view/note_strip.dart';

/// A note in a tab: its editor over the note's open document (shared with the other tabs
/// showing it), or why it can't be shown. Scrolls with [controller], which the tab owns so it
/// can keep the place. [onClose] closes the tab (the page of a note deleted elsewhere). A note
/// with a face ([NoteKind]: a deck of flashcards, a Kanban board) shows the page [faces] makes
/// for it instead, unless its text was picked ([facesAsTextProvider]).
class NoteView extends ConsumerWidget {
  const NoteView({
    super.key,
    required this.path,
    required this.controller,
    this.onClose,
    this.find,
    this.faces = const {},
    this.header,
  });

  final VaultPath path;
  final ScrollController controller;
  final VoidCallback? onClose;

  /// The page's find.
  final PageFind? find;

  /// The pages of the faces (the flashcards' `DeckPage`, the Kanban `BoardPage`).
  final Map<NoteKind, Widget Function(NoteDocument document)> faces;

  /// What the note's page shows before its text (a phone's title and line, `NoteHeading`).
  final Widget? header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final document = ref.watch(noteDocumentProvider(path));
    if (!document.hasValue) {
      if (document case AsyncError(:final error)) {
        return NoteMissing(title: 'Can’t open this note', message: describeVaultError(error));
      }
      return const SizedBox.expand();
    }
    return switch (document.value) {
      final NoteDocument document => _OpenNote(
        document: document,
        controller: controller,
        pageWidth: ref.watch(pageWidthProvider).maxWidth,
        mode: ref.watch(noteModeProvider(path)),
        onClose: onClose,
        find: find,
        faces: faces,
        asText: ref.watch(facesAsTextProvider.select((notes) => notes.contains(path))),
        header: header,
      ),
      null => NoteMissing(title: 'Can’t open this note', message: '“${path.name}” isn’t in the vault anymore.'),
    };
  }
}

/// The editor while the file is there, with "Updated from iPad" a moment after a sync brought a
/// change; the message once it is deleted under it, with Restore when another device deleted it. A
/// note with a face shows its page ([faces]) unless [asText]; a note that gets one while its text
/// is edited keeps its text (the mode menu shows the face).
class _OpenNote extends StatefulWidget {
  const _OpenNote({
    required this.document,
    required this.controller,
    required this.pageWidth,
    required this.mode,
    required this.onClose,
    required this.find,
    required this.faces,
    required this.asText,
    required this.header,
  });

  final NoteDocument document;
  final ScrollController controller;
  final Widget? header;
  final double pageWidth;
  final NoteMode mode;
  final VoidCallback? onClose;
  final PageFind? find;
  final Map<NoteKind, Widget Function(NoteDocument document)> faces;
  final bool asText;

  @override
  State<_OpenNote> createState() => _OpenNoteState();
}

class _OpenNoteState extends State<_OpenNote> {
  /// The note's face when last drawn.
  late NoteKind? _wasFace = _face;

  /// Its face, if the tab has a page for it.
  NoteKind? get _face => switch (NoteKind.of(widget.document.doc.text)) {
    final face? when widget.faces.containsKey(face) => face,
    _ => null,
  };

  /// The note got a face under the caret: its text stays.
  void _keepText() {
    final container = ProviderScope.containerOf(context, listen: false);
    final path = widget.document.path;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      container.read(facesAsTextProvider.notifier).show(path, text: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final document = widget.document;
    return ListenableBuilder(
      listenable: document,
      builder: (context, editor) {
        if (document.isMissing) {
          return document.deletedOn == null
              ? NoteMissing(
                  title: 'Can’t open this note',
                  message: '“${document.path.name}” isn’t in the vault anymore.',
                )
              : _DeletedElsewhere(document: document, device: document.deletedOn!, onClose: widget.onClose);
        }
        final face = _face;
        final became = face != null && face != _wasFace && !widget.asText;
        if (became) _keepText();
        _wasFace = face;
        final page = face != null && !widget.asText && !became ? widget.faces[face]!(document) : editor!;
        final update = document.remoteUpdate;
        final gap = context.tokens.gap;
        // Under the editing toolbar, where there is one.
        final strip =
            page == editor &&
            widget.mode != NoteMode.reading &&
            document.canEdit &&
            NoteStrip.fits(context) &&
            EditorScope.showsToolbar(context);
        // Always in the stack: the editor keeps its state as a word comes and goes over it.
        return Stack(
          fit: StackFit.expand,
          children: [
            page,
            Positioned(
              top: MediaQuery.paddingOf(context).top + (strip ? NoteStrip.height : 0) + gap,
              left: gap,
              right: gap,
              child: Column(
                spacing: gap,
                children: [
                  if (update != null)
                    _UpdatedFrom(
                      key: ValueKey(update.id),
                      device: update.device,
                      onDone: document.clearRemoteUpdate,
                    ),
                  SaveProblemBanner(document: document, what: 'this note'),
                ],
              ),
            ),
          ],
        );
      },
      child: NoteEditor(
        key: const Key('note-view'),
        document: document,
        controller: widget.controller,
        links: WorkspaceLinks(ProviderScope.containerOf(context, listen: false), document.path),
        pageWidth: widget.pageWidth,
        mode: widget.mode,
        find: widget.find,
        header: widget.header,
      ),
    );
  }
}

/// A note another device deleted while it was open here: Restore writes it back as it was
/// here (the sync uploads it again), Close closes the tab.
class _DeletedElsewhere extends StatefulWidget {
  const _DeletedElsewhere({required this.document, required this.device, required this.onClose});

  final NoteDocument document;
  final String device;
  final VoidCallback? onClose;

  @override
  State<_DeletedElsewhere> createState() => _DeletedElsewhereState();
}

class _DeletedElsewhereState extends State<_DeletedElsewhere> {
  var _failed = false;

  Future<void> _restore() async {
    final restored = await widget.document.restoreDeleted();
    if (mounted && !restored) setState(() => _failed = true);
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.document.path.name;
    return PageMessage(
      key: const Key('note-deleted-elsewhere'),
      picture: const CatPicture(CatEyes.crossed),
      title: 'Deleted on ${widget.device}',
      message: _failed
          ? 'Couldn’t restore “$name”'
          : '“$name” was deleted on ${widget.device}. You can restore it.',
      action: Wrap(
        spacing: context.tokens.gap,
        children: [
          if (widget.onClose case final close?)
            FButton(
              key: const Key('note-deleted-close'),
              variant: .outline,
              mainAxisSize: .min,
              onPress: close,
              child: const Text('Close'),
            ),
          FButton(
            key: const Key('note-restore'),
            mainAxisSize: .min,
            onPress: _restore,
            child: const Text('Restore'),
          ),
        ],
      ),
    );
  }
}

/// "Updated from iPad", for three seconds.
class _UpdatedFrom extends StatefulWidget {
  const _UpdatedFrom({super.key, required this.device, required this.onDone});

  final String device;
  final VoidCallback onDone;

  @override
  State<_UpdatedFrom> createState() => _UpdatedFromState();
}

class _UpdatedFromState extends State<_UpdatedFrom> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 3), widget.onDone);
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IconBadge(
    key: const Key('note-updated-from'),
    icon: AppIcons.sync,
    label: 'Updated from ${widget.device}',
  );
}

/// A page that can't be shown: why, centred. Its tab stays.
class NoteMissing extends StatelessWidget {
  const NoteMissing({super.key, required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) =>
      PageMessage(
        key: const Key('note-missing'),
        picture: const CatPicture(CatEyes.crossed),
        title: title,
        message: message,
      );
}

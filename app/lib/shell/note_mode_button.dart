import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../design/design.dart';
import '../editor/editor.dart';
import '../editor/note_mode.dart';
import '../services/services.dart';

/// The header's mode menu on a note's page (internal PARITY M20): its icon is the note's mode; the choice
/// holds for that note while the app runs. A note with a face ([NoteKind]) has it first: a deck of
/// flashcards Cards (FILE_FORMATS.md "Flashcards"), a Kanban board Board ("Kanban boards"); its
/// face, or its text in a mode.
class NoteModeButton extends ConsumerWidget {
  const NoteModeButton({super.key, required this.path});

  final VaultPath path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final document = ref.watch(noteDocumentProvider(path)).value;
    if (document == null) return _button(context, ref, face: null);
    return ListenableBuilder(
      listenable: document,
      builder: (context, _) => _button(context, ref, face: NoteKind.of(document.doc.text)),
    );
  }

  Widget _button(BuildContext context, WidgetRef ref, {required NoteKind? face}) {
    final mode = ref.watch(noteModeProvider(path));
    final shown = face != null && ref.watch(facesAsTextProvider.select((notes) => !notes.contains(path)));
    return ChromeButton(
      key: const Key('note-mode'),
      icon: shown ? face.icon : noteModeIcon(mode),
      semanticsLabel: 'View',
      onPress: () => showMenuOverlay(context: context, menu: noteModeGroups(ref, path)),
    );
  }
}

/// The menu item's key of a kind's own page.
Key _faceKey(NoteKind kind) => Key('note-mode-${kind.face.toLowerCase()}');

/// The mode menu's groups for the note at [path], as it is now: its face first when it has
/// one, then the three modes, the one shown checked (the header's mode menu).
List<FItemGroupMixin> noteModeGroups(WidgetRef ref, VaultPath path) {
  final document = ref.read(noteDocumentProvider(path)).value;
  final face = document == null ? null : NoteKind.of(document.doc.text);
  final mode = ref.read(noteModeProvider(path));
  final shown = face != null && !ref.read(facesAsTextProvider).contains(path);
  final faces = ref.read(facesAsTextProvider.notifier);
  return [
    if (face != null)
      FItemGroup(
        children: [
          MenuAction(
            key: _faceKey(face),
            icon: face.icon,
            title: face.face,
            checked: shown,
            onPress: () => faces.show(path, text: false),
          ),
        ],
      ),
    FItemGroup(
      children: [
        for (final m in NoteMode.values)
          MenuAction(
            key: ValueKey('note-mode-${m.name}'),
            title: m.label,
            checked: !shown && m == mode,
            onPress: () {
              if (face != null) faces.show(path, text: true);
              ref.read(noteModesProvider.notifier).choose(path, m);
            },
          ),
      ],
    ),
  ];
}

/// The same choices as [noteModeGroups]' on one row (a phone's ⋯): a face first, then Live, Source
/// and Read.
MenuChoices noteModeChoices(WidgetRef ref, VaultPath path) {
  final document = ref.read(noteDocumentProvider(path)).value;
  final face = document == null ? null : NoteKind.of(document.doc.text);
  final mode = ref.read(noteModeProvider(path));
  final shown = face != null && !ref.read(facesAsTextProvider).contains(path);
  final faces = ref.read(facesAsTextProvider.notifier);
  final modes = ref.read(noteModesProvider.notifier);
  return MenuChoices(
    choices: [
      if (face != null)
        MenuChoice(
          key: _faceKey(face),
          title: face.face,
          checked: shown,
          onPress: () => faces.show(path, text: false),
        ),
      for (final m in NoteMode.values)
        MenuChoice(
          key: ValueKey('note-mode-${m.name}'),
          title: switch (m) {
            NoteMode.livePreview => 'Live',
            NoteMode.source => 'Source',
            NoteMode.reading => 'Read',
          },
          name: m.label,
          checked: !shown && m == mode,
          onPress: () {
            if (face != null) faces.show(path, text: true);
            modes.choose(path, m);
          },
        ),
    ],
  );
}

IconData noteModeIcon(NoteMode mode) => switch (mode) {
  NoteMode.livePreview => FLucideIcons.textCursor,
  NoteMode.source => FLucideIcons.codeXml,
  NoteMode.reading => FLucideIcons.bookOpen,
};

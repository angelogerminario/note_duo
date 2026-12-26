import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obsidian_md/obsidian_md.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

import 'index_watch.dart';
import 'open_vault.dart';

/// The notes of a kind of their own, said by a property: they have their own icon, their own page in
/// place of the text, and a row in every "New" menu. The one list of them (internal 1736): what a
/// kind looks like is `NoteKindLook` (design), its page `TabPage`'s, its sketch Home's.
enum NoteKind {
  /// Flashcards (FILE_FORMATS.md "Flashcards").
  deck(
    id: 'flashcards',
    label: 'Flashcards',
    face: 'Cards',
    property: noteKindKey,
    marks: [flashcardsKind],
    newText: '---\nnoteduo: flashcards\n---\n\n',
  ),

  /// A Kanban board, the Kanban plugin's (FILE_FORMATS.md "Kanban boards").
  board(
    id: 'board',
    label: 'Kanban',
    face: 'Board',
    property: kanbanKey,
    marks: kanbanValues,
    newText: newKanbanBoard,
  );

  const NoteKind({
    required this.id,
    required this.label,
    required this.face,
    required this.property,
    required this.marks,
    required this.newText,
  });

  /// Its name in keys and command ids.
  final String id;

  /// What it is called; a new one's name too.
  final String label;

  /// Its page's name beside Live, Source and Read.
  final String face;

  /// The property that marks it, with one of [marks].
  final String property;
  final List<String> marks;

  /// What a new one holds.
  final String newText;

  /// The kind the note [text] says it is, or null for a plain note.
  static NoteKind? of(String text) => isFlashcardDeck(text)
      ? deck
      : isKanbanBoard(text)
      ? board
      : null;
}

/// The open vault's notes of one kind, asked again as the index changes.
final _kindPathsProvider = StreamProvider.family<Set<VaultPath>, NoteKind>((ref, kind) {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  if (session == null) return Stream.value(const {});
  return watchIndex(
    ref,
    session.index,
    (index) async => {for (final value in kind.marks) ...await index.notesWithProperty(kind.property, value)},
    const {},
  );
});

/// The open vault's paper canvases, for their icon.
final papersProvider = StreamProvider<Set<VaultPath>>((ref) {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  if (session == null) return Stream.value(const {});
  return watchIndex(ref, session.index, (index) async => {...await index.papers()}, const {});
});

/// The kind of each of the open vault's notes that has one ([NoteKind]); a note marked as two is the
/// first, as its text says ([NoteKind.of]).
final noteKindsProvider = Provider<Map<VaultPath, NoteKind>>(
  (ref) => {
    for (final kind in NoteKind.values.reversed)
      for (final path in ref.watch(_kindPathsProvider(kind)).value ?? const <VaultPath>{}) path: kind,
  },
);

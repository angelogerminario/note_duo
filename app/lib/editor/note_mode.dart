import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../services/device_preferences.dart';
import 'model/note_mode.dart';

export 'model/note_mode.dart';

/// The mode notes open in (Settings › App › Editor), kept in this device's preferences.
const noteModePreference = Preference<NoteMode>('note.mode', _savedMode, encode: Saved.name);

NoteMode _savedMode(Object? name) => NoteMode.named(Saved.text(name));

/// [noteModePreference], changed at once and saved.
final defaultNoteModeProvider = NotifierProvider<DefaultNoteMode, NoteMode>(DefaultNoteMode.new);

class DefaultNoteMode extends Notifier<NoteMode> {
  @override
  NoteMode build() => ref.watch(noteModePreference.provider);

  void choose(NoteMode mode) {
    state = mode;
    ref.read(devicePreferencesProvider.notifier).set(noteModePreference, mode).ignore();
  }
}

/// The modes picked for notes while the app runs; a note without one opens in the default.
final noteModesProvider = NotifierProvider<NoteModes, Map<VaultPath, NoteMode>>(NoteModes.new);

class NoteModes extends Notifier<Map<VaultPath, NoteMode>> {
  @override
  Map<VaultPath, NoteMode> build() => const {};

  void choose(VaultPath note, NoteMode mode) => state = {...state, note: mode};
}

/// The mode [VaultPath]'s note shows in.
final noteModeProvider = Provider.family<NoteMode, VaultPath>(
  (ref, note) => ref.watch(noteModesProvider.select((m) => m[note])) ?? ref.watch(defaultNoteModeProvider),
);

/// The notes of a kind with its own page (a deck, a board) shown as their text (the header's mode menu) while the
/// app runs; such a note shows its face otherwise.
final facesAsTextProvider = NotifierProvider<FacesAsText, Set<VaultPath>>(FacesAsText.new);

class FacesAsText extends Notifier<Set<VaultPath>> {
  @override
  Set<VaultPath> build() => const {};

  /// Shows [note]'s text, or its face.
  void show(VaultPath note, {required bool text}) =>
      state = text ? {...state, note} : ({...state}..remove(note));
}

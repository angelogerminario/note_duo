import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study/study.dart';
import 'package:vault/vault.dart';

import '../services/services.dart';

/// The records `.noteduo/flashcards.json` kept until they moved into the cards (internal 1381,
/// FILE_FORMATS.md): read, never added to. A deck opened takes its records out
/// ([OldStudyRecords.takeDeck]) to write them into its note; the file goes once it holds none. A
/// deck moved meanwhile takes its records along; the file changed by another device (sync) is
/// merged in, card by card. A picked folder that can't be written leaves the file as it is.
final oldStudyRecordsProvider = AsyncNotifierProvider<OldStudyRecords, StudyRecords>(OldStudyRecords.new);

class OldStudyRecords extends AsyncNotifier<StudyRecords> {
  static final path = Vault.metadataFolder.child('${StudyRecords.fileName}.json')!;

  KeptSave? _saves;

  @override
  Future<StudyRecords> build() async {
    final session = ref.watch(openVaultProvider.select((s) => s.value));
    if (session == null) return const StudyRecords();
    final follow = session.vault.changes.listen(_follow);
    ref.onDispose(() => unawaited(follow.cancel()));
    final saves = KeptSave(session.documents, ref.read(saveProblemsProvider.notifier), 'the study records');
    _saves = saves;
    ref.onDispose(saves.stop);
    onMetadataChange(ref, session, path, () => _reread(session));
    return _read(session);
  }

  static Future<StudyRecords> _read(VaultSession session) async {
    try {
      return StudyRecords.fromJson(await session.vault.readMetadata(StudyRecords.fileName));
    } on Object {
      return const StudyRecords(); // none, or unreadable
    }
  }

  /// The file changed (another device's, or our own write): merged into what is held.
  Future<void> _reread(VaultSession session) async {
    final read = await _read(session);
    if (!ref.mounted || ref.read(openVaultProvider).value != session) return;
    final now = state.value ?? const StudyRecords();
    final merged = StudyRecords.merge(now, read);
    if (jsonEncode(merged.toJson()) != jsonEncode(now.toJson())) state = AsyncData(merged);
  }

  void _follow(VaultChange change) {
    if (change case VaultMoved(:final from, :final to)) {
      if (state.value?.following(from.value, to.value) case final next?) _set(next);
    }
  }

  /// [deck]'s records, by card front, taken out of the file (none: empty).
  Map<String, CardRecord> takeDeck(VaultPath deck) {
    final now = state.value;
    final cards = now?.decks[deck.value];
    if (now == null || cards == null) return const {};
    _set(now.withoutDeck(deck.value));
    return cards;
  }

  void _set(StudyRecords next) {
    state = AsyncData(next);
    final session = ref.read(openVaultProvider).value;
    if (session == null || session.readOnly) return;
    final empty = next.decks.values.every((cards) => cards.isEmpty);
    final json = next.toJson();
    unawaited(
      _saves?.save(
        () => empty
            ? session.vault.deleteMetadata(StudyRecords.fileName)
            : session.vault.writeMetadata(StudyRecords.fileName, json),
      ),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import 'error_log.dart';

/// Something that couldn't be saved (a full disk, a vault gone read-only): what it was and why.
final class SaveProblem {
  const SaveProblem(this.what, this.error);

  /// What wasn't saved, in the middle of a sentence: "the settings", "“Plans”".
  final String what;
  final Object error;

  /// For the user: "Couldn’t save this note: the disk is full". Why only when there are plain
  /// words for it; the error log has the rest.
  String get words {
    final why = switch (error) {
      VaultAccessDenied() => 'the folder can’t be changed',
      VaultIoError(:final message) when _full.hasMatch(message) => 'the disk is full',
      _ => null,
    };
    return why == null ? 'Couldn’t save $what' : 'Couldn’t save $what: $why';
  }

  /// The systems' words for a full disk (ENOSPC on Unix, Windows' two).
  static final _full = RegExp('no space left|not enough space|disk is full', caseSensitive: false);

  @override
  String toString() => '$what: $error';
}

/// The last save that failed, for the app's toast (bootstrap); also kept in the error log.
/// Saves made in the background (a preference, the pins, an event) report here instead of
/// failing unseen. A note, a canvas or a PDF tells it on its page (`SaveProblemBanner`), and here
/// when no page shows it. One report per problem: who tries again doesn't report again.
final saveProblemsProvider = NotifierProvider<SaveProblems, SaveProblem?>(SaveProblems.new);

class SaveProblems extends Notifier<SaveProblem?> {
  @override
  SaveProblem? build() => null;

  void report(String what, Object error, [StackTrace? stack]) {
    if (!ref.mounted) return; // the app is closing
    state = SaveProblem(what, error);
    log(what, error, stack);
  }

  /// Only in the error log: what the user needn't be told, or sees on the page.
  void log(String what, Object error, [StackTrace? stack]) {
    if (!ref.mounted) return;
    ref.read(errorLogProvider.future).then((log) => log.record(error, stack, context: what)).ignore();
  }
}

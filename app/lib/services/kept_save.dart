import 'open_documents.dart';
import 'save_problems.dart';

/// The saves of a small file the app keeps in the vault (the pins), one after another. The last one
/// is kept when it fails: tried again before the next one, and whenever the open notes are saved.
/// Reported once, until one works.
final class KeptSave {
  KeptSave(OpenDocuments documents, this._problems, this.what) {
    stop = documents.addSave(flush);
  }

  final SaveProblems _problems;

  /// What it saves, for the user ([SaveProblem.what]).
  final String what;

  /// No longer tried again with the open notes.
  late final void Function() stop;

  Future<void> Function()? _waiting;
  Future<void> _tail = Future.value();
  var _failing = false;

  /// Saves with [write], which writes the whole file: it takes the place of one still waiting.
  Future<void> save(Future<void> Function() write) {
    _waiting = write;
    return flush();
  }

  /// Tries what is waiting. Never fails.
  Future<void> flush() => _tail = _tail.then((_) => _try());

  Future<void> _try() async {
    final write = _waiting;
    if (write == null) return;
    try {
      await write();
      _failing = false;
      if (identical(_waiting, write)) _waiting = null;
    } on Object catch (error, stack) {
      if (!_failing) _problems.report(what, error, stack);
      _failing = true;
    }
  }
}

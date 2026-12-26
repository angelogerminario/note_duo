import 'dart:async';

import 'package:sync/sync.dart' show ConflictCopy;
import 'package:vault/vault.dart';

/// The reads and writes of an open document's text file, one at a time and in the order they are asked
/// for, and its save a moment after the last edit. What is written, and how a change from elsewhere is
/// merged, stays the document's own.
class FileWork {
  FileWork(this.vault, {required this.delay, required this.save});

  final Vault vault;

  /// How long after the last edit [save] runs.
  final Duration delay;
  final Future<void> Function() save;

  Timer? _timer;
  Future<void> _last = Future.value();

  /// [save] in a moment, later again with each edit.
  void saveSoon() {
    _timer?.cancel();
    _timer = Timer(delay, () => unawaited(save()));
  }

  /// The save asked for with [saveSoon] doesn't run (it runs now, or there is nothing to save).
  void dontSave() => _timer?.cancel();

  /// Runs [work] after what was asked for before it, whether that worked or not.
  Future<T> queue<T>(Future<T> Function() work) {
    final result = _last.then((_) => work());
    _last = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  /// What the file at [path] holds; null when it can't be read.
  Future<String?> read(VaultPath path) async {
    try {
      return await vault.readText(path);
    } on VaultException {
      return null;
    }
  }

  /// Keeps [theirs], another version of the file at [path], as a conflict copy beside it. One that can't
  /// be written is let go: the document has all of its own, the copy is the extra.
  Future<void> keepCopy(VaultPath path, String theirs) async {
    try {
      await vault.writeText(VaultPath(ConflictCopy.name(path.value, elsewhere)), theirs);
    } on Object {
      return;
    }
  }

  /// The device named in a copy kept by a change from outside the app.
  static const elsewhere = 'elsewhere';
}

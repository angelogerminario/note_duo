import 'dart:async';

import 'package:vault/vault.dart' show VaultNotFound;

/// Told what couldn't be saved ("this event"), and why (`SaveProblems.report`).
typedef SaveFailed = void Function(String what, Object error, StackTrace stack);

/// The calendar's writes to the vault's event notes, one after another: a change made right after
/// another one of the same note reads the note as the first one left it.
class EventQueue {
  EventQueue({required this.refused, this.failed});

  /// The writes waiting are done and one of them failed: the notes don't have what was shown.
  final void Function() refused;

  /// Told after [refused], once however many writes a change took.
  final SaveFailed? failed;

  Future<void> _last = Future.value();
  int _waiting = 0;
  bool _anyFailed = false;
  ({String what, Object error, StackTrace stack})? _failure;

  /// [write] after the writes before it, its result; null when it failed: then [what] couldn't be
  /// saved ([failed]; null: the caller says so). [of]: the note it changes, whose being gone meanwhile
  /// is no failure. One that fails leaves the next ones to go.
  Future<T?> add<T>(Future<T> Function() write, {String? what, String? of}) {
    _waiting++;
    final made = _last
        .then((_) => write())
        .then<T?>(
          (v) => v,
          onError: (Object error, StackTrace stack) {
            _anyFailed = true;
            final gone = error is VaultNotFound && error.path.value == of;
            if (what != null && !gone) _failure ??= (what: what, error: error, stack: stack);
            return null;
          },
        )
        .then((v) {
          if (--_waiting == 0 && _anyFailed) _tell();
          return v;
        });
    _last = made;
    return made;
  }

  void _tell() {
    final failure = _failure;
    _anyFailed = false;
    _failure = null;
    refused();
    if (failure != null) failed?.call(failure.what, failure.error, failure.stack);
  }
}

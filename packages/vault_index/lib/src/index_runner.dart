import 'dart:async';
import 'dart:isolate';

import 'note_index.dart';

/// Runs work against a [NoteIndex] wherever it lives: the app keeps it in its own isolate
/// ([IsolateIndexRunner]), tests and tools in theirs ([InlineIndexRunner]).
///
/// Calls run one at a time, in order. A [run] body may be sent to another isolate, so it
/// must capture only sendable values (paths, strings, records; not `this` of an object
/// holding ports, streams or timers). The typed calls in `IndexQueries` are safe.
abstract interface class IndexRunner {
  Future<T> run<T>(T Function(NoteIndex index) body);

  /// An event after every call that changed the index (listeners re-query).
  Stream<void> get changes;

  /// Closes the index once the calls before it are done.
  Future<void> close();
}

/// A [NoteIndex] in the calling isolate.
final class InlineIndexRunner implements IndexRunner {
  InlineIndexRunner(this.index);

  /// An in-memory index (tests).
  InlineIndexRunner.inMemory() : index = NoteIndex.open();

  final NoteIndex index;
  final _changes = StreamController<void>.broadcast();
  Future<void> _tail = Future.value();

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<T> run<T>(T Function(NoteIndex index) body) {
    final result = _tail.then((_) {
      final before = index.writeCount;
      try {
        return body(index);
      } finally {
        if (index.writeCount != before) _changes.add(null);
      }
    });
    _tail = result.then((_) {}, onError: (_) {});
    return result;
  }

  @override
  Future<void> close() async {
    await _tail;
    index.close();
    await _changes.close();
  }
}

/// A [NoteIndex] in a worker isolate, so indexing and queries never run on the UI isolate.
final class IsolateIndexRunner implements IndexRunner {
  IsolateIndexRunner._(this._commands, this._replies, this._exit);

  /// Starts the worker and opens the index at [databasePath] there (null → in memory),
  /// starting over when the file is from a newer app or unreadable
  /// ([NoteIndex.openOrReset]).
  static Future<IsolateIndexRunner> spawn({String? databasePath}) async {
    final replies = ReceivePort(), exit = ReceivePort();
    await Isolate.spawn(_worker, (replies.sendPort, databasePath),
        debugName: 'vault_index', onExit: exit.sendPort, errorsAreFatal: false);
    final events = StreamIterator(replies);
    await events.moveNext();
    final first = events.current;
    if (first is! SendPort) {
      replies.close();
      exit.close();
      final (Object error, String stack) = first as (Object, String);
      Error.throwWithStackTrace(error, StackTrace.fromString(stack));
    }
    final runner = IsolateIndexRunner._(first, replies, exit);
    runner._listen(events);
    return runner;
  }

  final SendPort _commands;
  final ReceivePort _replies, _exit;
  final _pending = <int, (void Function(Object?), void Function(Object, StackTrace))>{};
  final _changes = StreamController<void>.broadcast();
  final _closed = Completer<void>();
  var _nextId = 0;
  var _closing = false;

  @override
  Stream<void> get changes => _changes.stream;

  void _listen(StreamIterator<Object?> events) {
    unawaited(() async {
      while (await events.moveNext()) {
        final message = events.current;
        if (message == null) break; // closed
        final (int id, bool ok, Object? value, bool wrote) = message as (int, bool, Object?, bool);
        if (wrote) _changes.add(null);
        final pending = _pending.remove(id);
        if (pending == null) continue;
        if (ok) {
          pending.$1(value);
        } else {
          final (Object error, String stack) = value! as (Object, String);
          pending.$2(error, StackTrace.fromString(stack));
        }
      }
      _shutDown();
    }());
    _exit.listen((_) => _shutDown());
  }

  void _shutDown() {
    if (_closed.isCompleted) return;
    for (final p in _pending.values) {
      p.$2(StateError('The index worker stopped'), StackTrace.current);
    }
    _pending.clear();
    _replies.close();
    _exit.close();
    unawaited(_changes.close());
    _closed.complete();
  }

  @override
  Future<T> run<T>(T Function(NoteIndex index) body) {
    if (_closing || _closed.isCompleted) return Future.error(StateError('The index is closed'));
    final completer = Completer<T>();
    final id = _nextId++;
    _pending[id] = ((value) => completer.complete(value as T), completer.completeError);
    try {
      _commands.send((id, body));
    } on ArgumentError catch (e, st) {
      // The body captured something that can't cross isolates.
      _pending.remove(id);
      return Future.error(e, st);
    }
    return completer.future;
  }

  @override
  Future<void> close() {
    if (!_closing) {
      _closing = true;
      _commands.send(null);
    }
    return _closed.future;
  }
}

void _worker((SendPort, String?) args) {
  final (replies, path) = args;
  final NoteIndex index;
  try {
    index = path == null ? NoteIndex.open() : NoteIndex.openOrReset(path);
  } catch (e, st) {
    _reply(replies, (e, st.toString()));
    return;
  }
  final commands = ReceivePort();
  replies.send(commands.sendPort);
  commands.listen((message) {
    if (message == null) {
      index.close();
      commands.close();
      Isolate.exit(replies, null); // even if a body left a port open
    }
    final (int id, Object? Function(NoteIndex) body) = message as (int, Object? Function(NoteIndex));
    final before = index.writeCount;
    try {
      final value = body(index);
      _reply(replies, (id, true, value, index.writeCount != before));
    } catch (e, st) {
      _reply(replies, (id, false, (e, st.toString()), index.writeCount != before));
    }
  });
}

/// Sends [message]; a result or error that can't cross isolates goes as a [RemoteError].
void _reply(SendPort port, Object? message) {
  try {
    port.send(message);
  } on ArgumentError catch (e) {
    port.send(switch (message) {
      (final int id, true, _, final bool wrote) => (id, false, (RemoteError("Result can't be sent: $e", ''), ''), wrote),
      (final int id, false, (final Object error, final String stack), final bool wrote) =>
        (id, false, (RemoteError('$error', stack), stack), wrote),
      (final Object error, final String stack) => (RemoteError('$error', stack), stack),
      _ => throw e,
    });
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals, setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_index/vault_index.dart';

/// [query] on [index] now and again after each change of the index, for a provider's stream
/// (Home's recent notes, the tags, a tag's notes). Changes that come while a query runs give
/// one more query, not one each (the indexer writes in bursts). A query that fails (the index
/// closed while the vault switches) gives [fallback]. An answer equal to the last one is not given
/// again: a save changes the index, rarely what is asked. Ends when [ref] is disposed.
Stream<T> watchIndex<T>(Ref ref, IndexRunner index, Future<T> Function(IndexRunner index) query, T fallback) {
  final out = StreamController<T>();
  var running = false, again = false;
  (T,)? last;
  Future<void> ask() async {
    if (running) {
      again = true;
      return;
    }
    running = true;
    do {
      again = false;
      T value;
      try {
        value = await query(index);
      } on Object {
        value = fallback;
      }
      if (out.isClosed) return;
      if (last case (final before,) when _same(before, value)) continue;
      last = (value,);
      out.add(value);
    } while (again);
    running = false;
  }

  unawaited(ask());
  final changes = index.changes.listen((_) => unawaited(ask()));
  ref.onDispose(() {
    unawaited(changes.cancel());
    unawaited(out.close());
  });
  return out.stream;
}

bool _same(Object? a, Object? b) => switch ((a, b)) {
  (final List<Object?> a, final List<Object?> b) => listEquals(a, b),
  (final Set<Object?> a, final Set<Object?> b) => setEquals(a, b),
  _ => a == b,
};

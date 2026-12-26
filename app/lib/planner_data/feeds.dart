import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data' show Uint8List;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';

import '../services/services.dart';
import 'subscriptions.dart';
import 'today.dart';

/// A subscription's feed on this device (internal 1105): its events as last fetched, the name
/// the feed gives itself, when it was fetched, what went wrong the last time, whether it is
/// being fetched.
@immutable
final class Feed {
  const Feed({this.events = const [], this.name, this.fetched, this.error, this.loading = false});

  final List<CalEvent> events;
  final String? name;
  final DateTime? fetched;

  /// The last fetch's failure, in words; null when it worked.
  final String? error;
  final bool loading;

  Feed copyWith({
    List<CalEvent>? events,
    String? name,
    DateTime? fetched,
    Object? error = _keep,
    bool? loading,
  }) => Feed(
    events: events ?? this.events,
    name: name ?? this.name,
    fetched: fetched ?? this.fetched,
    error: identical(error, _keep) ? this.error : error as String?,
    loading: loading ?? this.loading,
  );
}

const _keep = Object();

/// Fetches a feed's text (tests give their own).
typedef FeedFetch = Future<String> Function(Uri uri);

final feedFetchProvider = Provider<FeedFetch>((ref) => fetchFeed);

/// Reads a feed's text as calendar [calendar]'s (tests read it in their own isolate).
typedef FeedRead = Future<IcsFeed> Function(String text, String calendar);

final feedReadProvider = Provider<FeedRead>((ref) => _readInIsolate);

/// Top level: the closure takes only the text and the id to the isolate.
Future<IcsFeed> _readInIsolate(String text, String calendar) =>
    Isolate.run(() => readIcs(text, calendar: calendar));

/// What failed, in words: why a feed couldn't be fetched or read.
final class FeedFailure implements Exception {
  const FeedFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// [uri]'s text over the network (`fetchWeb`: 20 seconds, 20 MB at most), a page that isn't a
/// calendar refused.
Future<String> fetchFeed(Uri uri) async {
  final Uint8List bytes;
  try {
    bytes = await fetchWeb(uri, accept: 'text/calendar, */*', secureOnly: false);
  } on WebFetchFailure catch (e) {
    throw FeedFailure(e.message);
  }
  final text = utf8.decode(bytes, allowMalformed: true);
  if (!text.contains('BEGIN:VCALENDAR')) throw const FeedFailure('The link isn’t a calendar.');
  return text;
}

/// Where each feed's last copy is kept on this device (`<support>/feeds/<id>.ics`, its
/// modification time when it was fetched); tests keep theirs in memory.
abstract interface class FeedStore {
  Future<({String text, DateTime fetched})?> read(String id);
  Future<void> write(String id, String text, DateTime fetched);
  Future<void> delete(String id);
}

final feedStoreProvider = FutureProvider<FeedStore>((ref) async {
  final dirs = await ref.watch(appDirectoriesProvider.future);
  return FileFeedStore('${dirs.support}/feeds');
}, retry: noRetry);

final class FileFeedStore implements FeedStore {
  FileFeedStore(this.folder);
  final String folder;

  File _file(String id) =>
      Subscription.isId(id) ? File('$folder/$id.ics') : throw ArgumentError.value(id, 'id', 'not a feed’s');

  @override
  Future<({String text, DateTime fetched})?> read(String id) async {
    final f = _file(id);
    try {
      return (text: await f.readAsString(), fetched: await f.lastModified());
    } on FileSystemException {
      return null;
    }
  }

  @override
  Future<void> write(String id, String text, DateTime fetched) async {
    await Directory(folder).create(recursive: true);
    final f = _file(id);
    await f.writeAsString(text, flush: true);
    await f.setLastModified(fetched);
  }

  @override
  Future<void> delete(String id) async {
    try {
      await _file(id).delete();
    } on FileSystemException {
      // already gone
    }
  }
}

/// How old a feed's copy may be before it is fetched again (while the calendar is open).
const feedAge = Duration(hours: 1);

/// Each subscription's feed on this device, by its id: its copy read first, then fetched when
/// over [feedAge] old (on opening, then every quarter of an hour), or when asked ([Feeds.refresh]).
final feedsProvider = NotifierProvider.autoDispose<Feeds, Map<String, Feed>>(Feeds.new);

class Feeds extends Notifier<Map<String, Feed>> {
  /// The text each feed was last read from, so a name or a colour changed reads nothing again.
  final _texts = <String, String>{};
  Timer? _timer;

  @override
  Map<String, Feed> build() {
    final subs = ref.watch(subscriptionsProvider).value?.list ?? const <Subscription>[];
    _timer ??= Timer.periodic(const Duration(minutes: 15), (_) => _refreshOld());
    ref.onDispose(() {
      _timer?.cancel();
      _timer = null;
    });
    final before = stateOrNull ?? const <String, Feed>{};
    final ids = {for (final s in subs) s.id};
    // A subscription removed (here, or on another device): its copy goes.
    for (final id in before.keys.where((id) => !ids.contains(id)).toList()) {
      _texts.remove(id);
      unawaited(_store.then((s) => s?.delete(id)));
    }
    for (final s in subs.where((s) => !before.containsKey(s.id))) {
      unawaited(_open(s));
    }
    return {for (final s in subs) s.id: before[s.id] ?? const Feed(loading: true)};
  }

  Future<FeedStore?> get _store async {
    try {
      return await ref.read(feedStoreProvider.future);
    } on Object {
      return null;
    }
  }

  DateTime get _now => ref.read(clockProvider)();

  Subscription? _sub(String id) =>
      ref.read(subscriptionsProvider).value?.list.where((s) => s.id == id).firstOrNull;

  void _set(String id, Feed Function(Feed) change) {
    if (!ref.mounted || !state.containsKey(id)) return;
    state = {...state, id: change(state[id]!)};
  }

  /// Its copy, then the network when it is old or missing.
  Future<void> _open(Subscription s) async {
    final kept = await (await _store)?.read(s.id);
    if (kept != null) await _take(s.id, kept.text, kept.fetched);
    if (kept == null || _now.difference(kept.fetched) > feedAge) await refresh(s.id);
  }

  void _refreshOld() {
    for (final MapEntry(:key, :value) in state.entries) {
      if (!value.loading && (value.fetched == null || _now.difference(value.fetched!) > feedAge)) {
        unawaited(refresh(key));
      }
    }
  }

  Future<void> _take(String id, String text, DateTime fetched) async {
    if (_texts[id] == text) {
      _set(id, (f) => f.copyWith(fetched: fetched, error: null, loading: false));
      return;
    }
    try {
      final read = await ref.read(feedReadProvider)(text, feedCalendarId(id));
      _texts[id] = text;
      _set(id, (f) => Feed(events: read.events, name: read.name, fetched: fetched));
    } on Object {
      _set(id, (f) => f.copyWith(error: 'The calendar couldn’t be read.', loading: false));
    }
  }

  /// Subscription [id]'s feed fetched now; its last copy stays when it fails.
  Future<void> refresh(String id) async {
    final s = _sub(id), uri = s == null ? null : feedUri(s.url);
    if (s == null) return;
    if (uri == null) {
      _set(id, (f) => f.copyWith(error: 'The link isn’t a web address.', loading: false));
      return;
    }
    _set(id, (f) => f.copyWith(loading: true));
    try {
      final text = await ref.read(feedFetchProvider)(uri);
      final at = _now;
      await (await _store)?.write(id, text, at);
      await _take(id, text, at);
    } on Object catch (e) {
      _set(
        id,
        (f) => f.copyWith(
          error: e is FeedFailure ? e.message : 'The calendar couldn’t be fetched.',
          loading: false,
        ),
      );
    }
  }

  /// A feed fetched before its subscription is kept (subscribing): its copy and its events.
  Future<void> keep(String id, String text) async {
    final at = _now;
    await (await _store)?.write(id, text, at);
    if (ref.mounted && state.containsKey(id)) await _take(id, text, at);
  }
}

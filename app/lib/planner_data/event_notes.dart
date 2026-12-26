import 'dart:async';
import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';
import 'package:vault/vault.dart';

import '../services/services.dart';
import 'planner_settings.dart' show showPlannerFilesPreference;

/// The vault's events as read (FILE_FORMATS.md "Events"): every calendar folder's notes.
final class EventNotes {
  const EventNotes({this.folders = const {}, this.events = const {}, this.others = const {}});

  static const empty = EventNotes();

  /// The calendar folders: `Events/`'s folders (dot-folders aside), and `Events` itself when
  /// notes are right in it (internal 900).
  final Set<String> folders;

  /// The events, by note path ([CalEvent.id]).
  final Map<String, CalEvent> events;

  /// Notes in a calendar folder that aren't events (no day, a value unreadable): left alone.
  final Set<String> others;
}

/// The vault's events, read through the vault (an encrypted vault's too) when first asked
/// for, the notes' properties read off the UI isolate when there are many, and kept up to date
/// as the vault changes: only the notes that changed are read again (internal 914).
final eventNotesProvider = AsyncNotifierProvider<EventNotesNow, EventNotes>(
  EventNotesNow.new,
  retry: noRetry,
);

class EventNotesNow extends AsyncNotifier<EventNotes> {
  /// How long changes gather before they are read (a sync brings many at once).
  static const gather = Duration(milliseconds: 60);

  final _waiting = <VaultChange>[];
  Timer? _later;
  Future<void> _tail = Future.value();
  int _generation = 0;

  @override
  Future<EventNotes> build() async {
    final session = ref.watch(openVaultProvider.select((s) => s.value));
    final generation = ++_generation;
    _waiting.clear();
    if (session == null) return EventNotes.empty;
    final vault = session.vault;
    final changes = vault.changes.where(_touchesEvents).listen((change) {
      _waiting.add(change);
      _later?.cancel();
      _later = Timer(gather, () {
        _tail = _tail.then((_) => _catchUp(vault, generation)).catchError((Object _) {});
      });
    });
    ref.onDispose(() {
      _later?.cancel();
      unawaited(changes.cancel());
    });
    return readEventNotes(vault);
  }

  Future<void> _catchUp(Vault vault, int generation) async {
    if (_waiting.isEmpty || generation != _generation) return;
    final batch = [..._waiting];
    _waiting.clear();
    final current = state.hasValue && !state.isLoading ? state.requireValue : await future;
    final next = await updatedEventNotes(vault, current, batch);
    if (generation == _generation) state = AsyncData(next);
  }
}

bool _touchesEvents(VaultChange change) => switch (change) {
  VaultCreated(:final path) || VaultModified(:final path) || VaultDeleted(:final path) => _inEvents(path),
  VaultMoved(:final from, :final to) => _inEvents(from) || _inEvents(to),
  VaultRescanNeeded() => true,
};

bool _inEvents(VaultPath path) => path.value == eventsFolder || path.value.startsWith('$eventsFolder/');

/// Whether [path] is the calendar's or the to-do lists' (`Events/` and what is in it,
/// `To-do.md`): hidden in the Files list unless shown (internal 1009).
bool isPlannerPath(VaultPath path) => _inEvents(path) || path.value == todoPath;

/// What a list of notes leaves out (Home's Recent, the quick switcher's): [isPlannerPath]'s, unless
/// Settings shows them.
final hiddenNotesProvider = Provider<List<String>>(
  (ref) => ref.watch(showPlannerFilesPreference.provider) ? const [] : const [eventsFolder, todoPath],
);

/// A note to read: its path, its calendar, its text.
typedef EventText = ({String path, String calendar, String text});

/// Every calendar folder's notes, read.
Future<EventNotes> readEventNotes(Vault vault) async {
  final (folders, notes) = await _calendarNotes(vault);
  final events = <String, CalEvent>{}, others = <String>{};
  _take(await _read(vault, notes), events, others);
  return EventNotes(folders: folders, events: events, others: others);
}

/// The events whose `series:` names a note [names] says yes to, read from the vault (the
/// index doesn't read links in properties): the singles to follow a series that moves.
Future<List<CalEvent>> eventsNamingSeries(Vault vault, bool Function(String series) names) async {
  final (_, paths) = await _calendarNotes(vault);
  final notes = <EventText>[];
  for (final path in paths) {
    try {
      final text = await vault.readText(VaultPath(path));
      if (text.contains('series:')) notes.add((path: path, calendar: calendarOf(path)!, text: text));
    } on VaultException {
      // Gone meanwhile.
    }
  }
  return [
    for (final event in await readEvents(notes))
      if (event?.series case final series? when names(series)) event!,
  ];
}

/// The calendar folders and every note in them.
Future<(Set<String>, List<String>)> _calendarNotes(Vault vault) async {
  final (folders, notes) = await _listing(vault);
  for (final folder in folders) {
    if (folder == eventsFolder) continue;
    try {
      notes.addAll([
        for (final item in await vault.items(VaultPath(folder)))
          if (calendarOf(item.path.value) != null) item.path.value,
      ]);
    } on VaultException {
      // Gone meanwhile: its notes go with it.
    }
  }
  return (folders, notes);
}

/// [current] with [changes] taken: the notes they touch read again, those gone dropped, the
/// folders listed again; a rescan reads everything.
Future<EventNotes> updatedEventNotes(Vault vault, EventNotes current, List<VaultChange> changes) async {
  if (changes.any((c) => c is VaultRescanNeeded)) return readEventNotes(vault);
  final again = <String>{}, gone = <String>{};
  void came(VaultPath path) {
    if (calendarOf(path.value) == null) return;
    again.add(path.value);
    gone.remove(path.value);
  }

  void went(VaultPath path) {
    gone.add(path.value);
    again.remove(path.value);
  }

  for (final change in changes) {
    switch (change) {
      case VaultCreated(:final path) || VaultModified(:final path):
        came(path);
      case VaultDeleted(:final path):
        went(path);
      case VaultMoved(:final from, :final to):
        went(from);
        came(to);
      case VaultRescanNeeded():
    }
  }
  // A folder gone takes its notes (they come one by one too).
  bool isGone(String path) => gone.contains(path) || gone.any((g) => path.startsWith('$g/'));
  final events = {...current.events}..removeWhere((path, _) => isGone(path) || again.contains(path));
  final others = {...current.others}..removeWhere((path) => isGone(path) || again.contains(path));
  final (folders, _) = await _listing(vault);
  _take(await _read(vault, again), events, others);
  return EventNotes(folders: folders, events: events, others: others);
}

/// The calendar folders and the notes right in `Events/`.
Future<(Set<String>, List<String>)> _listing(Vault vault) async {
  final List<VaultItem> items;
  try {
    items = await vault.items(VaultPath(eventsFolder));
  } on VaultException {
    return (<String>{}, <String>[]);
  }
  final folders = {
    for (final item in items)
      if (item.kind == VaultItemKind.folder && !item.path.name.startsWith('.')) item.path.value,
  };
  final notes = [
    for (final item in items)
      if (calendarOf(item.path.value) != null) item.path.value,
  ];
  if (notes.isNotEmpty) folders.add(eventsFolder);
  return (folders, notes);
}

Future<List<(String, CalEvent?)>> _read(Vault vault, Iterable<String> paths) async {
  final notes = <EventText>[];
  for (final path in paths) {
    try {
      notes.add((path: path, calendar: calendarOf(path)!, text: await vault.readText(VaultPath(path))));
    } on VaultException {
      // Gone meanwhile, or unreadable: not an event.
    }
  }
  final events = await readEvents(notes);
  return [for (final (i, note) in notes.indexed) (note.path, events[i])];
}

void _take(List<(String, CalEvent?)> read, Map<String, CalEvent> events, Set<String> others) {
  for (final (path, event) in read) {
    if (event == null) {
      others.add(path);
    } else {
      events[path] = event;
    }
  }
}

/// From this many UTF-16 code units in all, notes are read in a worker isolate.
const readInIsolateFrom = 32 * 1024;

/// [notes] read as events (null: not one), in a worker isolate when they are many.
Future<List<CalEvent?>> readEvents(List<EventText> notes) {
  final size = notes.fold(0, (n, note) => n + note.text.length);
  return size < readInIsolateFrom ? Future.value(_readAll(notes)) : _readInIsolate(notes);
}

/// Top level: the closure takes only the notes to the isolate.
Future<List<CalEvent?>> _readInIsolate(List<EventText> notes) => Isolate.run(() => _readAll(notes));

List<CalEvent?> _readAll(List<EventText> notes) => [for (final note in notes) _readOne(note)];

CalEvent? _readOne(EventText note) {
  try {
    return readEvent(note.text, path: note.path, calendar: note.calendar);
  } on Object {
    return null; // never one note's oddity for the whole calendar
  }
}

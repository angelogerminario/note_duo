import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:planner/planner.dart';
import 'package:vault/vault.dart';

import '../services/services.dart';
import 'event_notes.dart' show eventsNamingSeries;

/// The calendar's changes to the vault; null while no vault is open or it can't be written.
final eventWritesProvider = Provider.autoDispose<EventWrites?>((ref) {
  final actions = ref.watch(noteActionsProvider);
  if (actions == null || !actions.canWrite) return null;
  return EventWrites(actions);
});

/// Events and calendars written as Full Calendar writes them (FILE_FORMATS.md "Events",
/// internal 902): a new event a new note named `date title` in its calendar's folder; a change
/// only the keys that changed (the rest byte for byte), through the note's open document when
/// a tab has it; the note renamed when its name would change (its title, its day, its repeat)
/// and moved when its calendar does, the links to it following. A series' `series:` links
/// (in properties, which the index doesn't read as links) are followed here.
final class EventWrites {
  EventWrites(this.actions);

  final NoteActions actions;

  Vault get _vault => actions.session.vault;

  /// [event] as a new note in its calendar (the folder made when missing); its path.
  Future<String> create(CalEvent event) async {
    final path = eventPath(event, await _taken(event.calendar));
    await _vault.create(VaultPath(path), encodeText(eventNote(event)));
    return path;
  }

  /// [before]'s note made [after]; its path after (renamed or moved).
  Future<String> update(CalEvent before, CalEvent after) async {
    final from = before.id;
    await _edit(from, (text) => applyEdits(text, eventEdits(text, before, after)));
    // A day skipped makes a weekly note an `rrule` one (the plugin's `recurring` has no skipped
    // days), whose name would differ: the note keeps its name.
    final renamed = eventNoteName(before) != eventNoteName(after.copyWith(skipped: before.skipped));
    if (!renamed && before.calendar == after.calendar) return from;
    final name = renamed ? eventNoteName(after) : VaultPath(from).stem;
    final to = freeNotePath('${after.calendar}/$name', await _taken(after.calendar), self: from);
    if (to == from) return from;
    await actions.moveTo(VaultPath(from), VaultPath(to));
    await _follow(from, to);
    return to;
  }

  /// The note to the vault's trash (a series' own times stay, as events of their own); where it is there.
  Future<VaultPath> delete(CalEvent event) => actions.trash(VaultPath(event.id));

  /// The note [delete] put in the trash back in its calendar.
  Future<void> restore(VaultPath inTrash) => actions.restore(inTrash);

  /// One time of [series] left out (deleted on its own): the day in its `skipDates`. The
  /// series' path after.
  Future<String> skip(CalEvent series, DateTime day) => update(series, series.skipping(day));

  /// One time of [series] changed on its own ("this time only", internal 898): the day left
  /// out of the series and [single] (from [CalEvent.detached], then edited) a note naming it.
  /// The single's path. It is made first (the series' note keeps its name): should the vault stop
  /// taking writes between the two, that day is never lost.
  Future<String> changeOnce(CalEvent series, DateTime day, CalEvent single) async {
    final path = await create(single.copyWith(id: '', series: series.id));
    try {
      await skip(series, day);
    } on Object {
      await actions.trash(VaultPath(path)).then<void>((_) {}, onError: (Object _) {});
      rethrow;
    }
    return path;
  }

  // Calendars: `Events/`'s folders, their colour the folder's look.

  /// A new calendar named [name] (a number added when taken) with [color]; its id.
  Future<String> createCalendar(String name, {String? color}) async {
    await _vault.createFolder(VaultPath(eventsFolder));
    final folder = await actions.createFolder(VaultPath(eventsFolder), name: name);
    if (color != null) await actions.setFolderLook(folder, FolderLook(color: color));
    return folder.value;
  }

  /// [calendar]'s colour (null: the default), its icon kept.
  Future<void> setCalendarColor(String calendar, String? color) async {
    final folder = VaultPath(calendar);
    final look = (await _vault.folderLooks())[folder] ?? const FolderLook();
    await actions.setFolderLook(folder, look.withColor(color));
  }

  /// [calendar] renamed, its events' links following; its new id.
  Future<String> renameCalendar(String calendar, String name) async {
    final to = await actions.rename(VaultPath(calendar), name);
    await _follow(calendar, to.value, folder: true);
    return to.value;
  }

  /// [calendar] to the trash with its events.
  Future<void> deleteCalendar(String calendar) => actions.trash(VaultPath(calendar));

  // Helpers.

  /// The note paths in [calendar]'s folder (none when it doesn't exist yet).
  Future<Set<String>> _taken(String calendar) async {
    try {
      return {for (final item in await _vault.items(VaultPath(calendar))) item.path.value};
    } on VaultNotFound {
      return const {};
    }
  }

  /// The note at [path] changed by [change]: in its open document when a tab has it (its
  /// unsaved words kept), else in the file.
  Future<void> _edit(String path, String Function(String text) change) async {
    final open = actions.session.documents.documents.where((d) => d.path.value == path).firstOrNull;
    if (open?.openText case final text?) {
      final next = change(text);
      if (next == text || await open!.replaceText(next)) return;
    }
    final file = VaultPath(path);
    final text = await _vault.readText(file);
    final next = change(text);
    if (next != text) await _vault.writeText(file, next);
  }

  /// The singles whose series was at [from] (or in it, a [folder]) name it at [to].
  Future<void> _follow(String from, String to, {bool folder = false}) async {
    String? moved(String series) => series == from
        ? to
        : (folder && series.startsWith('$from/') ? '$to${series.substring(from.length)}' : null);
    // Read after the move: a single in a renamed calendar is in it already.
    final singles = await eventsNamingSeries(_vault, (series) => moved(series) != null);
    for (final single in singles) {
      try {
        await _edit(
          single.id,
          (text) =>
              applyEdits(text, eventEdits(text, single, single.copyWith(series: moved(single.series!)))),
        );
      } on VaultException {
        // Gone meanwhile.
      }
    }
  }
}

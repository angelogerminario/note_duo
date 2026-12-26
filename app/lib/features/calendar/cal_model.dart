import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart' show LocalDate;
import 'package:planner/planner.dart';

import '../../planner_data/event_look.dart';

export '../../planner_data/event_look.dart' show ColorNameOn, defaultEventColor, holidayColorAt, holidayColors;

// What the calendar shows, as its screen sees it: the vault's calendars, To-do.md's lists and the
// holidays side by side (internal 893), the to-dos as tasks.

/// What a calendar of the sidebar holds.
enum CalendarKind {
  /// A calendar folder of the vault (`Events/Work`): its notes are the events.
  events,

  /// A list of `To-do.md` (a `## ` heading): its to-dos.
  tasks,

  /// The holidays of the country picked (read-only).
  holidays,

  /// A calendar subscribed to by link (read-only, its feed fetched on each device; internal
  /// 1104).
  subscription,

  /// A calendar of this device's accounts (iCloud, Google, Exchange; internal 1111): changed
  /// through the system's calendars when its account lets it ([Calendar.writable]).
  device,

  /// A calendar of a CalDAV account signed in to on this device (iCloud, Fastmail, Nextcloud;
  /// internal 1128): changed on its server when the account may ([Calendar.writable]).
  caldav,
}

/// A calendar of the sidebar.
@immutable
final class Calendar {
  const Calendar({
    required this.id,
    required this.name,
    required this.color,
    this.kind = CalendarKind.events,
    this.writable = true,
  });

  /// A calendar folder's path (`Events/Work`), a to-do list's [taskListId], a country's
  /// holidays' (`holidays:IT`, `holidayCalendarId`), a subscription's (`feed:q8f3k2`), a
  /// device calendar's (`device:<its id>`) or a CalDAV one's (`caldav:<account>:<its path>`).
  final String id;
  final String name;

  /// A named colour (`blue`, the folder looks') or `#RRGGBB`.
  final String color;
  final CalendarKind kind;

  /// Whether a device calendar's account lets it be changed (a shared one read-only, the
  /// birthdays').
  final bool writable;

  bool get readOnly => switch (kind) {
    CalendarKind.holidays || CalendarKind.subscription => true,
    CalendarKind.device || CalendarKind.caldav => !writable,
    _ => false,
  };
  bool get isTasks => kind == CalendarKind.tasks;

  @override
  bool operator ==(Object other) =>
      other is Calendar &&
      other.id == id &&
      other.name == name &&
      other.color == color &&
      other.kind == kind &&
      other.writable == writable;

  @override
  int get hashCode => Object.hash(id, name, color, kind, writable);
}

/// Whether [id] is a country's holidays' (`holidays:IT`: no folder path is one, they all start
/// with `Events`).
bool isHolidaysId(String id) => id.startsWith('holidays:');

/// A to-do list's calendar id (its heading's words: what the device keeps hidden, internal 901).
String taskListId(String title) => 'todo:$title';

/// A to-do list's title from its [taskListId]; null for another calendar.
String? taskListTitle(String id) => id.startsWith('todo:') ? id.substring(5) : null;

/// To-do lists have no colour of their own in `To-do.md`: graphite, apart from the events'.
const todoListColor = 'gray';

/// The colours a calendar or an event can take: the folder looks' named colours.
enum CalColor {
  red('Red'),
  orange('Orange'),
  yellow('Yellow'),
  green('Green'),
  teal('Teal'),
  cyan('Cyan'),
  blue('Blue'),
  purple('Purple'),
  gray('Graphite');

  const CalColor(this.label);
  final String label;

  /// The one named [name]; null for another (a `#RRGGBB`, none).
  static CalColor? named(String? name) => values.where((c) => c.name == name?.toLowerCase()).firstOrNull;

  Color on(BuildContext context) => name.on(context);
}

/// A to-do of `To-do.md` as the calendar shows it: ticked, given a day, edited there through
/// To-do.md's note.
@immutable
final class Task {
  const Task(this.todo, {required this.listTitle});

  final Todo todo;

  /// Its list's heading.
  final String listTitle;

  /// Names it while the note doesn't change above it (a row's key).
  String get id => '${todo.list}/${todo.at}/${todo.title}';

  /// Its list's calendar id.
  String get list => taskListId(listTitle);
  String get title => todo.title;
  DateTime? get due => todo.due == null ? null : dateOf(todo.due!);
  bool get isDone => todo.done;
  String? get link => todo.link;
  String? get location => todo.place;
  String? get notes => todo.notes;
  bool get flagged => todo.flagged;

  /// Not done and its day gone by: it comes along to today.
  bool isLate(DateTime today) => todo.isLate(LocalDate(today.year, today.month, today.day));

  @override
  bool operator ==(Object other) =>
      other is Task &&
      other.id == id &&
      other.todo.due == todo.due &&
      other.todo.done == todo.done &&
      other.listTitle == listTitle;

  @override
  int get hashCode => Object.hash(id, todo.due, todo.done, listTitle);
}

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obsidian_md/obsidian_md.dart' show LocalDate, TaskPriority, TaskReminder;
import 'package:planner/planner.dart';

import '../design/design.dart';
import 'on_first_line.dart';
import 'today.dart';
import 'todo_delete.dart';
import 'todo_editor.dart';
import 'todo_edits.dart';
import 'todo_state.dart';

/// How much of a to-do its row says: `full`, its day, list, link and place under its words;
/// `boxed` (a day's box in the calendar), its day at the end of the line and the rest under it;
/// `line` (a sidebar), its words cut to one line, the flag and the day at its end, nothing under it.
enum TodoLook { full, boxed, line }

/// A to-do, the same on the To-do screen and in the calendar (internal 1164): forui's checkbox (as
/// a task in a note and a card on a board), its words and right after them a flag when flagged (red
/// when urgent), both level with the words' first line; under them its day (red when late, the
/// accent today), its reminder, in Upcoming and the calendar its list, its link and place, a dot between them. A tap
/// edits it, or does what [onOpen] says; a long press (a right click) has the quick changes. In a
/// vault that can't be written it only shows.
class TodoRow extends ConsumerWidget {
  const TodoRow(
    this.todo, {
    super.key,
    required this.file,
    this.showList = false,
    this.showDay = true,
    this.look = TodoLook.full,
    this.picked = false,
    this.onOpen,
    this.listColor,
    this.drag,
    this.padding,
  });

  final Todo todo;

  /// `To-do.md` as it is now (the lists to move to, the list's name).
  final TodoFile file;
  final bool showList;

  /// Whether it says its day (not under that day's heading).
  final bool showDay;
  final TodoLook look;

  /// The one whose details show beside the list, marked.
  final bool picked;

  /// A tap's, in place of the editor in a panel.
  final VoidCallback? onOpen;

  /// Its list's colour in the calendar: a dot before the list's name.
  final Color? listColor;

  /// Dragged (onto a day of the calendar): what it carries and what follows the pointer. A
  /// touch holds first; a hold that doesn't move shows the menu ([DragWithMenu]).
  final ({Object data, Widget feedback})? drag;

  /// Round its words (else the list's sides and a little above and below: the calendar's
  /// schedule lines it up with its events).
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.theme.colors, tokens = context.tokens;
    final edits = writableTodos(ref);
    final full = look == TodoLook.full, line = look == TodoLook.line;
    final due = todo.due;
    final meta = [
      if (due != null && showDay && full) DueLabel(due, done: todo.done),
      if (todo.reminder case final r? when !todo.done)
        _Chip(
          icon: AppIcons.reminder,
          text: _reminderWords(
            r,
            ref.watch(todayProvider),
            context.clock,
            heading: showDay ? null : todo.due,
          ),
        ),
      if (showList && todo.list < file.lists.length)
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            if (listColor case final color?)
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            Text(file.lists[todo.list].title, style: context.text.mutedXs),
          ],
        ),
      if (todo.link case final link?) _Chip(icon: AppIcons.link, text: shortLink(link)),
      if (todo.place case final place?) _Chip(icon: AppIcons.place, text: place),
    ];
    final style = line ? context.text.sm : context.text.md;
    // Room round the words: the list's sides, the pressed or picked row's fill reaching half into them.
    final side = tokens.padding / 2;
    final flat = padding != null;
    final row = FTappable(
      key: Key('todo-${todo.title}'),
      selected: picked,
      onPress: edits == null ? null : onOpen ?? () => editTodo(context, todo),
      builder: (context, variants, child) => Padding(
        padding: flat ? EdgeInsets.zero : EdgeInsets.symmetric(horizontal: side),
        child: AnimatedContainer(
          duration: context.motion(Motion.light),
          decoration: BoxDecoration(
            color: picked
                ? colors.primary.withValues(alpha: 0.14)
                : variants.contains(FTappableVariant.pressed) || variants.contains(FTappableVariant.hovered)
                ? colors.muted
                : colors.muted.withValues(alpha: 0),
            borderRadius: flat ? null : context.theme.style.borderRadius.md,
          ),
          child: child,
        ),
      ),
      child: Padding(
        padding:
            padding ??
            EdgeInsets.symmetric(
              horizontal: tokens.padding - side,
              // Tighter where a second line makes it tall enough for a finger.
              vertical: tokens.gap * (line || meta.isNotEmpty ? 0.75 : 1.1),
            ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: tokens.gap * 1.5,
          children: [
            OnFirstLine(
              style: style,
              child: FCheckbox(
                key: Key('check-${todo.title}'),
                value: todo.done,
                enabled: edits != null,
                onChange: (_) => edits?.toggle(todo),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: tokens.gap,
                    children: [
                      Flexible(
                        child: Text(
                          todo.title,
                          maxLines: line ? 1 : null,
                          overflow: line ? TextOverflow.ellipsis : null,
                          style: todo.done
                              ? style.copyWith(
                                  color: colors.mutedForeground,
                                  decoration: TextDecoration.lineThrough,
                                  decorationColor: colors.mutedForeground,
                                )
                              : style,
                        ),
                      ),
                      if (todo.flagged)
                        OnFirstLine(
                          style: style,
                          child: Icon(
                            AppIcons.flag,
                            key: Key('flag-of-${todo.title}'),
                            size: 15,
                            color: todo.urgent ? tokens.named.red : tokens.named.orange,
                            semanticLabel: TodoFlag.of(todo).label,
                          ),
                        ),
                    ],
                  ),
                  if (meta.isNotEmpty && !line)
                    Wrap(
                      spacing: 4,
                      runSpacing: 2,
                      children: [
                        for (final (i, m) in meta.indexed)
                          i == meta.length - 1
                              ? m
                              : Row(
                                  mainAxisSize: MainAxisSize.min,
                                  spacing: 4,
                                  children: [
                                    Flexible(child: m),
                                    Text('·', style: context.text.mutedXs),
                                  ],
                                ),
                      ],
                    ),
                ],
              ),
            ),
            if (due != null && showDay && !full)
              OnFirstLine(
                style: style,
                child: DueLabel(due, done: todo.done),
              ),
          ],
        ),
      ),
    );
    final menu = edits == null ? const <FItemGroupMixin>[] : _menu(context, edits, ref.read(todayProvider));
    if (drag case (:final data, :final feedback) when edits != null && !todo.done) {
      return DragWithMenu<Object>(
        data: data,
        feedback: feedback,
        menu: menu,
        anchor: childDragAnchorStrategy,
        child: row,
      );
    }
    if (menu.isEmpty) return row;
    return AppContextMenu(menu: menu, child: row);
  }

  /// A reminder's day and time: "Tomorrow 14:30"; under the [heading] of its own day the time only.
  static String _reminderWords(
    TaskReminder r,
    DateTime today,
    String Function(DateTime) clock, {
    LocalDate? heading,
  }) {
    final day = dateOf(r.day), minutes = r.minutes;
    return [
      if (minutes == null || r.day != heading) dayWords(day, today),
      if (minutes != null) clock(DateTime(day.year, day.month, day.day, 0, minutes)),
    ].join(' ');
  }

  List<FItemGroupMixin> _menu(BuildContext context, TodoEdits edits, DateTime today) {
    void due(DateTime? d) => edits.setDue(todo, d == null ? null : localDateOf(d));
    return [
      FItemGroup(
        children: [
          MenuAction(icon: FLucideIcons.sun, title: 'Today', onPress: () => due(today)),
          MenuAction(icon: FLucideIcons.sunrise, title: 'Tomorrow', onPress: () => due(addDays(today, 1))),
          MenuAction(
            icon: FLucideIcons.calendarArrowUp,
            title: 'Next Week',
            onPress: () => due(nextWeek(today)),
          ),
          if (todo.due != null)
            MenuAction(icon: FLucideIcons.calendarX, title: 'No Date', onPress: () => due(null)),
        ],
      ),
      FItemGroup(
        children: [
          MenuAction(
            key: const Key('todo-flag'),
            icon: AppIcons.flag,
            title: todo.flagged ? 'Unflag' : 'Flag',
            onPress: () => edits.setPriority(todo, todo.flagged ? TaskPriority.normal : TaskPriority.high),
          ),
          if (!todo.urgent)
            MenuAction(
              key: const Key('todo-urgent'),
              icon: AppIcons.urgency,
              title: 'Urgent',
              onPress: () => edits.setPriority(todo, TodoFlag.urgent.priority),
            ),
          MenuSubmenu(
            title: 'Move To',
            icon: FLucideIcons.listTodo,
            submenu: [
              FItemGroup(
                children: [
                  for (final (i, l) in file.lists.indexed)
                    MenuAction(
                      title: l.title,
                      checked: i == todo.list,
                      onPress: i == todo.list ? null : () => edits.move(todo, l),
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
      FItemGroup(
        children: [
          MenuAction(
            key: const Key('todo-delete-item'),
            icon: AppIcons.delete,
            title: 'Delete',
            destructive: true,
            onPress: () => deleteTodo(Notices.of(context), edits, todo),
          ),
        ],
      ),
    ];
  }
}

/// A to-do's day, said as near as it is ([dayWords]): red when late, the accent today, muted
/// when done.
class DueLabel extends ConsumerWidget {
  const DueLabel(this.due, {super.key, this.done = false});

  final LocalDate due;
  final bool done;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.theme.colors, today = ref.watch(todayProvider);
    final days = daysBetween(today, dateOf(due));
    final color = done
        ? colors.mutedForeground
        : days < 0
        ? context.tokens.named.red
        : days == 0
        ? colors.primary
        : colors.mutedForeground;
    return Text(dayWords(dateOf(due), today), style: context.text.xs.copyWith(color: color));
  }
}

/// A link's words without its scheme and `www.`: "meet.google.com/abc-defg-hij" (a to-do's,
/// an event's).
String shortLink(String link) => link.replaceFirst(RegExp(r'^[a-z]+://(www\.)?'), '');

/// A to-do's link or place: its icon and its words, cut short.
class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 3,
    children: [
      Icon(icon, size: 11, color: context.theme.colors.mutedForeground),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 180),
        child: Text(text, style: context.text.mutedXs, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    ],
  );
}

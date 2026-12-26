import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart';
import 'cal_manage.dart';
import 'cal_model.dart';
import 'cal_state.dart';
import 'common.dart';
import 'event_alerts.dart';
import 'holiday_picker.dart';

/// A calendar's row, as the app sidebar's rows (forui's [FSidebarItem]; internal 1006): its
/// colour's dot (a list's icon, a country's flag), its name, its checkbox at the end; a tap
/// shows or hides it. A hold (a right click) has what can change: a vault's calendar Rename…,
/// Colour and Delete… (its folder and its events to the trash, after saying how many),
/// a list Rename… and Delete…, a country's holidays Region…, Colour and Remove, a
/// subscription when it was fetched, Refresh, Rename…, Colour and Unsubscribe… (internal 1107); all
/// of them Notifications, how its events notify on this device (internal 1289).
/// A subscription that couldn't be fetched shows a cloud with a mark before its checkbox.
class CalendarRow extends ConsumerWidget {
  const CalendarRow({super.key, required this.calendar});

  final Calendar calendar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = CalScope.book(context), colors = context.theme.colors;
    final c = calendar, shown = !state.hidden.contains(c.id), color = c.color.on(context);
    final menu = switch (c.kind) {
      CalendarKind.events when state.canEdit => _calendarMenu(context, state),
      CalendarKind.tasks when state.canEditTasks => _listMenu(context, state),
      CalendarKind.holidays when state.settings != null => _holidaysMenu(context, ref, state),
      CalendarKind.subscription => _subscriptionMenu(context, state),
      // Not the app's to change: only how it notifies here.
      _ when state.settings != null => [
        FItemGroup(children: [alertsMenu(state, c)]),
      ],
      _ => const <FItemGroupMixin>[],
    };
    Widget row = FSidebarItem(
      key: Key('calendar-${c.id}'),
      icon: switch (c.kind) {
        CalendarKind.tasks => Icon(FLucideIcons.listChecks, color: color),
        CalendarKind.holidays => Icon(AppIcons.flag, color: color),
        CalendarKind.events ||
        CalendarKind.subscription ||
        CalendarKind.device ||
        CalendarKind.caldav => ColorDot(color, size: 12),
      },
      label: Row(
        spacing: context.tokens.gap,
        children: [
          Expanded(
            child: RowName(c.name, style: shown ? null : TextStyle(color: colors.mutedForeground)),
          ),
          if (state.feedOf(c.id)?.feed case final f? when f.error != null)
            Icon(
              FLucideIcons.cloudAlert,
              key: Key('feed-failed-${c.id}'),
              size: 14,
              color: colors.mutedForeground,
            ),
          IgnorePointer(
            child: FCheckbox(key: Key('box-${c.id}'), value: shown, onChange: (_) {}),
          ),
        ],
      ),
      onPress: () => state.toggleCalendar(c.id),
    );
    if (menu.isNotEmpty) row = AppContextMenu(menu: menu, child: row);
    return SidebarRowSlot(child: row);
  }

  List<FItemGroupMixin> _calendarMenu(BuildContext context, CalBook state) {
    final c = calendar;
    Future<void> rename() async {
      final name = await askName(context, title: 'Rename Calendar', initial: c.name);
      if (name == null || name.trim().isEmpty || name.trim() == c.name) return;
      if (await state.renameCalendar(c.id, name) == null && context.mounted) {
        await _sorry(
          context,
          'Couldn’t Rename “${c.name}”',
          'Another calendar or folder may have that name.',
        );
      }
    }

    Future<void> delete() async {
      if (await _confirmDelete(context, c.name, state.eventCount(c.id))) await state.deleteCalendar(c.id);
    }

    return [
      FItemGroup(
        children: [
          MenuAction(
            key: const Key('rename-calendar'),
            icon: AppIcons.rename,
            title: 'Rename…',
            onPress: rename,
          ),
          _colors(context, state),
          alertsMenu(state, calendar),
        ],
      ),
      FItemGroup(
        children: [
          MenuAction(
            key: const Key('delete-calendar'),
            icon: AppIcons.delete,
            title: 'Delete…',
            destructive: true,
            onPress: delete,
          ),
        ],
      ),
    ];
  }

  List<FItemGroupMixin> _listMenu(BuildContext context, CalBook state) {
    final c = calendar;
    Future<void> rename() async {
      final name = await askName(context, title: 'Rename List', initial: c.name);
      if (name != null && name.trim() != c.name) state.renameList(c.id, name);
    }

    Future<void> delete() async {
      final count = state.listOf(c.id)?.items.length ?? 0;
      if (await confirmDeleteList(context, c.name, count)) state.deleteList(c.id);
    }

    return [
      FItemGroup(
        children: [
          MenuAction(key: const Key('rename-list'), icon: AppIcons.rename, title: 'Rename…', onPress: rename),
          alertsMenu(state, calendar),
        ],
      ),
      FItemGroup(
        children: [
          MenuAction(
            key: const Key('delete-list'),
            icon: AppIcons.delete,
            title: 'Delete…',
            destructive: true,
            onPress: delete,
          ),
        ],
      ),
    ];
  }

  List<FItemGroupMixin> _subscriptionMenu(BuildContext context, CalBook state) {
    final c = calendar, edits = state.subscriptionEdits, feed = state.feedOf(c.id);
    if (edits == null || feed == null) return const [];
    final id = feed.sub.id, f = feed.feed;
    final status = switch ((f.loading, f.error, f.fetched)) {
      (true, _, _) => 'Fetching…',
      (_, final error?, _) => error,
      (_, _, final at?) => 'Updated ${listDate(at, state.now, use24Hour: context.use24Hour)}',
      _ => 'Not fetched yet',
    };
    Future<void> rename() async {
      final name = (await askName(context, title: 'Rename Calendar', initial: c.name))?.trim();
      if (name != null && name.isNotEmpty && name != c.name) await edits.rename(id, name);
    }

    Future<void> unsubscribe() async {
      if (await _confirmUnsubscribe(context, c.name)) await edits.unsubscribe(id);
    }

    return [
      FItemGroup(
        children: [
          MenuAction(key: const Key('feed-status'), title: status),
          MenuAction(
            key: const Key('refresh-feed'),
            icon: AppIcons.sync,
            title: 'Refresh',
            onPress: () => unawaited(edits.refresh(id)),
          ),
        ],
      ),
      if (edits.canEdit)
        FItemGroup(
          children: [
            MenuAction(
              key: const Key('rename-subscription'),
              icon: AppIcons.rename,
              title: 'Rename…',
              onPress: rename,
            ),
            _colors(context, state),
            alertsMenu(state, calendar),
          ],
        ),
      FItemGroup(
        children: [
          MenuAction(
            key: const Key('unsubscribe'),
            icon: AppIcons.delete,
            title: 'Unsubscribe…',
            destructive: true,
            onPress: unsubscribe,
          ),
        ],
      ),
    ];
  }

  List<FItemGroupMixin> _holidaysMenu(BuildContext context, WidgetRef ref, CalBook state) {
    final c = calendar;
    final pick = state.holidayPicks.where((p) => holidayCalendarId(p) == c.id).firstOrNull;
    final country = pick == null ? null : ref.watch(holidayTableProvider).value?.country(pick.country);
    return [
      FItemGroup(
        children: [
          if (pick != null && country != null && country.regions.isNotEmpty)
            MenuAction(
              key: const Key('holiday-region'),
              icon: AppIcons.place,
              title: 'Region…',
              onPress: () => pickHolidayRegion(
                context,
                country,
                current: (region: pick.region),
                onPick: (region) => state.setHolidayRegion(c.id, region),
              ),
            ),
          _colors(context, state),
          alertsMenu(state, calendar),
        ],
      ),
      FItemGroup(
        children: [
          MenuAction(
            key: const Key('remove-holidays'),
            icon: AppIcons.delete,
            title: 'Remove',
            destructive: true,
            onPress: () => state.removeHolidays(c.id),
          ),
        ],
      ),
    ];
  }

  /// The calendar colours, the one it has checked.
  MenuSubmenu _colors(BuildContext context, CalBook state) => MenuSubmenu(
    key: const Key('calendar-color'),
    title: 'Color',
    icon: AppIcons.color,
    submenu: [
      FItemGroup(
        children: [
          for (final k in CalColor.values)
            MenuAction(
              key: Key('set-${k.name}'),
              leading: ColorDot(k.on(context)),
              title: k.label,
              checked: k.name == calendar.color,
              onPress: () => state.setCalendarColor(calendar.id, k),
            ),
        ],
      ),
    ],
  );
}

/// Asks before calendar [name]'s folder goes to the trash with its [count] events; true to go.
Future<bool> _confirmDelete(BuildContext context, String name, int count) async =>
    await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AppDialog(
        title: Text('Delete “$name”?'),
        body: Text(
          'The '
          'calendar${count == 0 ? ' moves' : ' and its ${count == 1 ? 'event' : '$count events'} move'} '
          'to the vault’s .trash folder.',
        ),
        actions: [
          const DialogButton.cancel(),
          DialogButton(
            key: const Key('delete-calendar-confirm'),
            label: 'Delete',
            destructive: true,
            onPress: () => Navigator.of(dialog).pop(true),
          ),
        ],
      ),
    ) ??
    false;

/// Asks before subscription [name] goes (from every device that opens the vault); true to go.
Future<bool> _confirmUnsubscribe(BuildContext context, String name) async =>
    await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AppDialog(
        title: Text('Unsubscribe from “$name”?'),
        body: const Text(
          'Removes its events on every device that uses this vault. You can subscribe again with '
          'the link.',
        ),
        actions: [
          const DialogButton.cancel(),
          DialogButton(
            key: const Key('unsubscribe-confirm'),
            label: 'Unsubscribe',
            destructive: true,
            onPress: () => Navigator.of(dialog).pop(true),
          ),
        ],
      ),
    ) ??
    false;

Future<void> _sorry(BuildContext context, String title, String message) =>
    showMessage(context, title: title, message: message);

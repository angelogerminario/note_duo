import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/design.dart';
import 'cal_manage.dart';
import 'cal_state.dart';
import 'caldav_section.dart';
import 'calendar_rows.dart';
import 'device_section.dart';
import 'holiday_picker.dart';
import 'side_section.dart';
import 'subscribe_dialog.dart';

/// The calendars in sections that fold (internal 1006): Calendars (the vault's, its folders in
/// `Events/`), To-do lists (To-do.md's), Holidays (the countries picked on this device), Subscriptions
/// (calendars by link, internal 1107) and each of the device's accounts (iCloud, Google; internal
/// 1111) or the button that asks for them, each CalDAV account added on this device and the section
/// that adds one (internal 1132), each a title with its icon; + at a title's end adds one (a calendar,
/// a list, a country, a link), a hold on a row changes it ([CalendarRow]), a hold on a title shows or
/// hides all of its section. [together]: all of them fold away under one title, Calendars, that says
/// how many show; the vault's own then say so.
class CalendarSections extends ConsumerWidget {
  const CalendarSections({super.key, this.together = false});

  final bool together;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = CalScope.book(context);
    final [calendars, lists, holidays, subscriptions] = state.groups;
    final canSubscribe = state.subscriptionEdits?.canEdit ?? false;
    Future<void> newCalendar() async {
      final name = await askName(context, title: 'New Calendar');
      if (name != null && name.trim().isNotEmpty) await state.createCalendar(name.trim());
    }

    Future<void> newList() async {
      final name = await askName(context, title: 'New List');
      if (name != null && name.trim().isNotEmpty) await state.addList(name.trim());
    }

    final sections = <Widget>[
      _section(
        context,
        state,
        id: 'calendars',
        group: calendars,
        title: together ? 'In This Vault' : null,
        onAdd: state.canEdit ? newCalendar : null,
        empty: 'No calendars yet',
      ),
      _section(
        context,
        state,
        id: 'lists',
        group: lists,
        onAdd: state.canEditTasks ? newList : null,
        empty: 'No lists in To-do.md',
      ),
      _section(
        context,
        state,
        id: 'holidays',
        group: holidays,
        onAdd: state.settings == null ? null : () => unawaited(pickHolidayCountry(context, ref, state)),
        empty: 'No countries',
      ),
      _section(
        context,
        state,
        id: 'subscriptions',
        group: subscriptions,
        onAdd: canSubscribe ? () => unawaited(subscribeToCalendar(context, state)) : null,
        empty: canSubscribe ? 'No subscriptions' : 'None',
      ),
      for (final a in state.accounts)
        _section(context, state, id: 'account-${a.id}', group: a.group, onAdd: null, empty: 'None'),
      const DeviceCalendarsSection(),
      for (final a in state.calDavAccounts)
        _section(
          context,
          state,
          id: 'caldav-${a.id}',
          group: a.group,
          onAdd: null,
          empty: (state.calDavData(a.id)?.loading ?? false) ? 'Syncing…' : 'No calendars',
          more: calDavAccountMenu(context, state, a.id),
          footer: CalDavProblem(a.id),
        ),
      const CalDavAddSection(),
    ];
    if (!together) return SliverMainAxisGroup(slivers: sections);
    final all = [
      for (final g in [
        ...state.groups,
        for (final a in [...state.accounts, ...state.calDavAccounts]) a.group,
      ])
        ...g.calendars,
    ];
    final shown = all.where((c) => !state.hidden.contains(c.id)).length;
    return SideSection(
      id: 'all',
      title: 'Calendars',
      icon: AppIcons.calendar,
      startsFolded: true,
      words: '$shown of ${all.length} shown',
      slivers: sections,
    );
  }

  Widget _section(
    BuildContext context,
    CalBook state, {
    required String id,
    required CalGroup group,
    String? title,
    required VoidCallback? onAdd,
    required String empty,
    List<FItemGroupMixin> more = const [],
    Widget? footer,
  }) {
    final hidden = group.calendars.where((c) => state.hidden.contains(c.id)).length;
    return SideSection(
      id: id,
      title: title ?? group.name,
      icon: group.icon,
      rows: true,
      action: onAdd == null ? null : AppIcons.add,
      onAction: onAdd,
      menu: [
        if (group.calendars.isNotEmpty)
          FItemGroup(
            children: [
              MenuAction(
                key: Key('side-$id-all'),
                icon: hidden > 0 ? AppIcons.show : AppIcons.hide,
                title: hidden > 0 ? 'Show All' : 'Hide All',
                onPress: () => state.toggleGroup(group),
              ),
            ],
          ),
        ...more,
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final c in group.calendars) CalendarRow(key: ValueKey(c.id), calendar: c),
          if (group.calendars.isEmpty) SidebarHint(empty),
          ?footer,
        ],
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import 'cal_state.dart';
import 'caldav_dialog.dart';
import 'side_section.dart';

/// A CalDAV account's section's menu (a hold on its title; internal 1132): when it was synced
/// (or what went wrong), Sync Now, Remove Account… (from this device; the server keeps all).
List<FItemGroupMixin> calDavAccountMenu(BuildContext context, CalBook state, String id) {
  final data = state.calDavData(id), sync = state.calDavSync, edits = state.calDavAccountEdits;
  if (sync == null || edits == null) return const [];
  final status = switch ((data?.loading, data?.error, data?.synced)) {
    (true, _, _) => 'Syncing…',
    (_, final error?, _) => error,
    (_, _, final at?) => 'Synced ${listDate(at, state.now, use24Hour: context.use24Hour)}',
    _ => 'Not synced yet',
  };
  Future<void> remove() async {
    final name = state.calDavAccount(id)?.name ?? 'the account';
    final sure = await askConfirm(
      context,
      id: 'caldav-remove',
      title: 'Remove “$name”?',
      message: 'Removes its calendars and password from this device. Nothing changes on the server.',
      action: 'Remove',
      destructive: true,
    );
    if (sure) await edits.remove(id);
  }

  return [
    FItemGroup(
      children: [
        MenuAction(key: const Key('caldav-status'), title: status),
        MenuAction(
          key: const Key('caldav-sync'),
          icon: AppIcons.sync,
          title: 'Sync Now',
          onPress: () => unawaited(sync.sync(id, all: true)),
        ),
        MenuAction(
          key: const Key('caldav-remove'),
          icon: AppIcons.delete,
          title: 'Remove…',
          destructive: true,
          onPress: remove,
        ),
      ],
    ),
  ];
}

/// What went wrong the last time CalDAV account [id] synced, under its calendars; nothing
/// when it worked.
class CalDavProblem extends StatelessWidget {
  const CalDavProblem(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context) {
    final error = CalScope.book(context).calDavData(id)?.error;
    if (error == null) return const SizedBox.shrink();
    final tokens = context.tokens;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: tokens.gap, vertical: tokens.gap / 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: tokens.gap,
        children: [
          Icon(FLucideIcons.cloudAlert, size: 14, color: context.theme.colors.mutedForeground),
          Expanded(
            child: Text(error, key: Key('caldav-problem-$id'), style: context.text.mutedSm),
          ),
        ],
      ),
    );
  }
}

/// The sidebar's last calendar section: CalDAV accounts (iCloud, Fastmail, Nextcloud, another
/// server) added on this device; + at its title adds one (internal 1132).
class CalDavAddSection extends StatelessWidget {
  const CalDavAddSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = CalScope.book(context), edits = state.calDavAccountEdits;
    if (edits == null) return const SliverToBoxAdapter();
    final tokens = context.tokens;
    void add() => unawaited(addCalDavAccount(context, edits));
    return SideSection(
      id: 'caldav',
      title: 'CalDAV Accounts',
      icon: FLucideIcons.atSign,
      action: AppIcons.add,
      onAction: add,
      child: state.calDavAccounts.isEmpty
          ? Padding(
              padding: EdgeInsets.fromLTRB(tokens.padding, tokens.gap / 2, tokens.padding, tokens.gap / 2),
              child: Text(
                'Add calendars from iCloud, Fastmail, Nextcloud or another CalDAV server',
                key: const Key('caldav-text'),
                style: context.text.mutedSm,
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

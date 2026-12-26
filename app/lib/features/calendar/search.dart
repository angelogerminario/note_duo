import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import 'cal_state.dart';
import 'common.dart';
import 'rows.dart';

/// The search field of the sidebar and the phone's drawer.
class SearchField extends StatelessWidget {
  const SearchField({super.key, required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => SearchBox(
    key: const Key('search'),
    control: .managed(controller: controller),
    hint: 'Search events and to-dos',
    inRows: true,
  );
}

/// What [query] finds: each event once (its next time, else its last), under its day; then
/// the tasks. A tap on an event goes to its day ([onDay]) and shows it.
class SearchResults extends StatelessWidget {
  const SearchResults({super.key, required this.query, required this.onDay});

  final String query;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context) {
    final state = CalScope.book(context), tokens = context.tokens;
    final found = state.search(query);
    if (found.events.isEmpty && found.tasks.isEmpty) {
      return Padding(
        padding: EdgeInsets.all(tokens.padding),
        child: Text(nothingFound(query), style: context.text.mutedSm),
      );
    }
    return ListView(
      key: const Key('search-results'),
      padding: EdgeInsets.only(bottom: endRoom(context)),
      children: [
        // Headed as the notes' search results are (internal 1164).
        if (found.events.isNotEmpty) const SidebarHeader(key: Key('found-events'), label: 'Events'),
        for (final o in found.events)
          FTappable(
            key: Key('found-${o.event.title}'),
            onPress: () => onDay(o.day),
            builder: (context, variants, child) =>
                RowPress(variants, side: tokens.padding / 2, child: child!),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(tokens.padding / 2, tokens.gap, tokens.padding / 2, 0),
                  child: Text(
                    nearDay(o.day, state.today) ?? longDay(o.day, thisYear: state.today.year),
                    style: context.text.mutedXs.medium,
                  ),
                ),
                IgnorePointer(
                  child: EventRow(
                    o,
                    day: o.day,
                    padding: EdgeInsets.symmetric(horizontal: tokens.padding / 2, vertical: tokens.gap * 0.85),
                  ),
                ),
              ],
            ),
          ),
        if (found.tasks.isNotEmpty) const SidebarHeader(key: Key('found-todos'), label: 'To-dos'),
        for (final t in found.tasks) TaskRow(t, key: ValueKey(t.id)),
      ],
    );
  }
}

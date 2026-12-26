import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import 'cal_state.dart';
import 'calendar_sections.dart';
import 'event_detail.dart';
import 'next_days.dart';
import 'search.dart';

/// A search field over the sidebar's sections; its results take their place.
class _Searching extends StatefulWidget {
  const _Searching({required this.onDay, required this.sections});

  /// An event found: its day is picked.
  final ValueChanged<DateTime> onDay;
  final Widget sections;

  @override
  State<_Searching> createState() => _SearchingState();
}

class _SearchingState extends State<_Searching> {
  final _query = TextEditingController();

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SidebarSearch(child: SearchField(controller: _query)),
        const SizedBox(height: sidebarListGap),
        Expanded(
          child: query.isNotEmpty
              ? SearchResults(key: const Key('side-search'), query: query, onDay: widget.onDay)
              : KeyedSubtree(key: const Key('side-sections'), child: widget.sections),
        ),
      ],
    );
  }
}

/// A phone's part of the sidebar: search, the views as the app sidebar's rows, then the calendars'
/// sections ([CalendarSections], internal 1006).
class PhoneSections extends StatelessWidget {
  const PhoneSections({super.key, this.onPicked, this.end = 0});

  final VoidCallback? onPicked;
  final double end;

  static const _icons = {
    CalView.schedule: FLucideIcons.listTree,
    CalView.threeDays: FLucideIcons.columns3,
    CalView.month: FLucideIcons.calendarRange,
  };

  @override
  Widget build(BuildContext context) {
    final state = CalScope.of(context), tokens = context.tokens;
    return _Searching(
      onDay: (d) {
        state
          ..selectDay(d)
          ..showView(CalView.schedule, wide: false);
        onPicked?.call();
      },
      sections: CustomScrollView(
        primary: false,
        slivers: [
          SliverToBoxAdapter(child: SizedBox(height: tokens.gap * 0.5)),
          SidebarSection(
            sliver: SliverList.list(
              children: [
                for (final v in CalView.phone)
                  SidebarRowSlot(
                    child: FSidebarItem(
                      key: Key('drawer-${v.name}'),
                      icon: Icon(_icons[v]),
                      label: Text(v.label),
                      selected: state.view == v,
                      onPress: () {
                        state.showView(v, wide: false);
                        onPicked?.call();
                      },
                    ),
                  ),
              ],
            ),
          ),
          const CalendarSections(),
          SliverToBoxAdapter(child: SizedBox(height: end + tokens.padding)),
        ],
      ),
    );
  }
}

/// The sidebar with room, "what is next?": search, then sections that fold as the app's sidebar's
/// do: Today and the next seven days ([TodaySection], [NextDaysSection]: events and to-dos
/// together; a to-do drags onto a day of the calendar), then every calendar under one title
/// ([CalendarSections]). The month is the calendar's own, on the right: no small month here.
class WideSections extends StatelessWidget {
  const WideSections({super.key, this.onPicked, this.end = 0});

  final VoidCallback? onPicked;
  final double end;

  @override
  Widget build(BuildContext context) {
    // Its own place: an event in its lists and in the month opens only where tapped.
    return DetailPlace(
      name: 'side',
      child: _Searching(
        onDay: (d) {
          CalScope.read(context)
            ..selectDay(d)
            ..showView(CalView.week, wide: true);
          onPicked?.call();
        },
        sections: CustomScrollView(
          primary: false,
          slivers: [
            const TodaySection(),
            const NextDaysSection(),
            const CalendarSections(together: true),
            SliverToBoxAdapter(child: SizedBox(height: end + context.tokens.padding)),
          ],
        ),
      ),
    );
  }
}

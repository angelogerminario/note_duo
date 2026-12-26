import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/design.dart';
import 'cal_state.dart';
import 'calendar_data.dart';
import 'common.dart';
import 'device_writes.dart';
import 'fold_calendar.dart';
import 'tapped_alert.dart';
import 'views.dart';

/// The Calendar screen's page: in a compact window the strip of days unfolding into the month, over Schedule
/// or 3 Days; Week and Month with room. Its search, views and calendars are in the app's sidebar
/// (`CalendarSide`).
class CalendarScreen extends ConsumerWidget {
  const CalendarScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(calStateProvider);
    return CalScope(
      state: state,
      child: DeviceProblems(
        state: state,
        child: TappedAlert(
          state: state,
          child: KeyedSubtree(
            key: const Key('calendar-screen'),
            child: isPhone(context) ? const _PhonePage() : const _WidePage(),
          ),
        ),
      ),
    );
  }
}

/// A phone: the header (the month, large), the strip of days that unfolds into the month ([FoldCalendar]: a
/// tap on the title or the grabber, or a pull), the view under it (Schedule first); Today and + in the header
/// (the bar at the bottom is the screens': internal 1079).
class _PhonePage extends StatelessWidget {
  const _PhonePage();

  @override
  Widget build(BuildContext context) {
    final state = CalScope.of(context);
    final view = state.view.within(CalView.phone), under = state.under.within(CalView.phone);
    final fold = state.fold;
    return ScreenPage(
      header: ScreenHeader(
        title: 'Calendar',
        heading: GestureDetector(
          key: const Key('title'),
          behavior: HitTestBehavior.opaque,
          onTap: () => state.setFold(fold == Fold.strip ? Fold.full : Fold.strip, wide: false),
          child: titleFor(state, view, style: ScreenHeader.titleStyle(context)),
        ),
        actions: [const TodayButton(), if (state.canEdit) const AddButton()],
      ),
      body: FoldCalendar(
        phone: true,
        below: KeyedSubtree(key: ValueKey(under), child: viewOf(under, wide: false)),
      ),
    );
  }
}

/// With room: a one-line header (the sidebar's button, the month, ‹ Today ›, Week · Month, +; a narrow one
/// without ‹ ›) over the calendar on top ([FoldCalendar]: the strip of days unfolding into the month, Month
/// being it unfolded) and the view under it.
class _WidePage extends StatelessWidget {
  const _WidePage();

  @override
  Widget build(BuildContext context) {
    final state = CalScope.of(context);
    final view = state.wideView.within(CalView.wide), under = state.wideUnder.within(CalView.wide);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, header) => ScreenHeader(
            title: 'Calendar',
            heading: _MonthRow(state: state, view: view),
            actions: [
              // At most a little under half the header: the month's name keeps room.
              ViewTabs(maxWidth: header.maxWidth * 0.45),
              if (state.canEdit) const AddButton(),
            ],
          ),
        ),
        Expanded(
          child: FoldCalendar(
            phone: false,
            below: KeyedSubtree(key: ValueKey(under), child: viewOf(under, wide: true)),
          ),
        ),
      ],
    );
  }
}

/// The month's name, then ‹ Today ›. The name has its place first: without room for all of it
/// beside them, ‹ › go (a swipe turns weeks and months too).
class _MonthRow extends StatelessWidget {
  const _MonthRow({required this.state, required this.view});

  final CalState state;
  final CalView view;

  @override
  Widget build(BuildContext context) {
    final style = ScreenHeader.titleStyle(context), gap = context.tokens.gap;
    return ListenableBuilder(
      listenable: state.shownDays,
      builder: (context, _) => LayoutBuilder(
        builder: (context, box) {
          // Today's word with its padding, and the two arrows, all with their gaps.
          final today = textWidth(context, 'Today', context.text.sm.medium) + 32;
          final arrows = 2 * (44 + gap);
          final whole = textWidth(context, titleOf(state, view), style) + gap + today + arrows;
          final turns = whole <= box.maxWidth;
          return Row(
            spacing: gap,
            children: [
              Expanded(child: titleFor(state, view, style: style)),
              if (turns)
                HeaderButton(
                  key: const Key('back'),
                  icon: FLucideIcons.chevronLeft,
                  label: 'Back',
                  onPress: () => step(state, view, -1),
                ),
              const TodayButton(),
              if (turns)
                HeaderButton(
                  key: const Key('forward'),
                  icon: FLucideIcons.chevronRight,
                  label: 'Forward',
                  onPress: () => step(state, view, 1),
                ),
            ],
          );
        },
      ),
    );
  }
}

import 'package:flutter/widgets.dart';

import '../design/design.dart';
import '../platform/system_words.dart';
import 'history_sessions.dart';
import 'history_timeline.dart';
import 'version_note.dart' show amountWords;

/// A step's time in the list, under its day: "9:12 – 9:40", "21:05", "Now".
String stepTime(BuildContext context, HistoryTimeline timeline, HistoryStep step) {
  if (step.isNow) return 'Now';
  String clock(DateTime d) => clockTime(d.toLocal(), use24Hour: MediaQuery.alwaysUse24HourFormatOf(context));
  final session = step.session!;
  final whole = session != timeline.opened;
  return whole && session.end.difference(session.start) > const Duration(minutes: 1)
      ? '${clock(session.start)} – ${clock(session.end)}'
      : clock(timeline.versionOf(step)!.commit.date);
}

/// "Today, 9:40": the step on the page.
String stepTitle(BuildContext context, HistoryTimeline timeline, HistoryStep step) =>
    switch (timeline.versionOf(step)) {
      null => 'Now',
      final version => dayAndTime(
        version.commit.date.toLocal(),
        DateTime.now(),
        use24Hour: MediaQuery.alwaysUse24HourFormatOf(context),
      ),
    };

/// Who saved it, and how many times: "Mac · 4 saves", "Mac · save 2 of 4".
String stepDetail(HistoryTimeline timeline, HistoryStep step) {
  final session = step.session;
  if (session == null) return 'This ${SystemWords.here.deviceName}';
  final count = session.versions.length;
  if (count == 1) return session.devices;
  if (session != timeline.opened) return '${session.devices} · $count saves';
  final version = timeline.versionOf(step)!;
  final n = count - session.versions.indexOf(version);
  return '${version.commit.device ?? version.commit.authorName} · save $n of $count';
}

/// The versions beside the note, by day, each with how much it changed; a session of several saves
/// opens on them.
class HistoryList extends StatefulWidget {
  const HistoryList({super.key, required this.timeline});

  final HistoryTimeline timeline;

  @override
  State<HistoryList> createState() => _HistoryListState();
}

class _HistoryListState extends State<HistoryList> {
  final _selected = GlobalKey();
  HistoryStep? _last;

  /// The arrows went to a row out of sight: it comes into it.
  void _follow() {
    final step = widget.timeline.selected;
    if (step == _last) return;
    _last = step;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _selected.currentContext;
      if (row == null || !row.mounted) return;
      for (final edge in [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        Scrollable.ensureVisible(row, alignmentPolicy: edge);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    _follow();
    final timeline = widget.timeline, gap = context.tokens.gap;
    Widget row(HistoryStep step, {bool within = false}) => _Row(
      key: step == timeline.selected ? _selected : null,
      timeline: timeline,
      step: step,
      within: within,
    );
    return ColoredBox(
      color: context.tokens.sidebarBackground,
      child: SingleChildScrollView(
        key: const Key('history-list'),
        padding: EdgeInsets.symmetric(horizontal: gap, vertical: gap),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (timeline.steps.firstOrNull case final step? when step.isNow) row(step),
            for (final (day, sessions) in timeline.days ?? const <(DateTime, List<HistorySession>)>[]) ...[
              Padding(
                padding: EdgeInsets.fromLTRB(gap * 1.25, gap * 1.5, gap, gap / 2),
                child: Text(recentDayHeading(day, DateTime.now()), style: context.text.mutedXs.semiBold),
              ),
              for (final session in sessions) ...[
                if (session == timeline.opened) _Opened(timeline: timeline, session: session),
                for (final step in timeline.steps)
                  if (step.session == session) row(step, within: session == timeline.opened),
              ],
            ],
            if (timeline.shallow)
              Padding(
                padding: EdgeInsets.all(gap * 1.25),
                child: Text(
                  'Older versions weren’t downloaded with this vault.',
                  style: context.text.mutedXs,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({super.key, required this.timeline, required this.step, required this.within});

  final HistoryTimeline timeline;
  final HistoryStep step;

  /// A save of the opened session, under its heading.
  final bool within;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap, colors = context.theme.colors;
    final selected = step == timeline.selected, session = step.session;
    final corner = context.theme.style.borderRadius.md;
    return Row(
      children: [
        Expanded(
          child: FTappable(
            key: Key(switch (timeline.versionOf(step)) {
              null => 'history-now',
              final version => 'history-version-${version.commit.id}',
            }),
            selected: selected,
            semanticsInMutuallyExclusiveGroup: true,
            onPress: () => pickWithTap(context, selected ? null : () => timeline.select(step)),
            builder: (context, variants, child) => RowPress(selected ? const {} : variants, child: child!),
            child: Container(
              padding: EdgeInsets.fromLTRB(gap * (within ? 3 : 1.25), gap * 0.75, gap * 1.25, gap * 0.75),
              decoration: BoxDecoration(
                borderRadius: corner,
                color: selected ? context.tokens.ui.sidebarAccent : null,
              ),
              child: Row(
                spacing: gap * 1.25,
                children: [
                  Container(
                    width: gap * 1.1,
                    height: gap * 1.1,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected ? colors.primary : colors.background,
                      border: Border.all(color: selected ? colors.primary : colors.mutedForeground, width: 2),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          stepTime(context, timeline, step),
                          style: selected ? context.text.sm.medium : context.text.sm,
                        ),
                        Text(stepDetail(timeline, step), style: context.text.mutedXs),
                      ],
                    ),
                  ),
                  if (timeline.amountOf(step) case final amount?) AmountText(amount),
                ],
              ),
            ),
          ),
        ),
        if (!within && session != null && session.versions.length > 1)
          ChromeButton(
            key: Key('history-session-${session.latest.commit.id}'),
            icon: FLucideIcons.chevronRight,
            semanticsLabel: 'Show each save',
            onPress: () => timeline.toggle(session),
          ),
      ],
    );
  }
}

/// The opened session over its saves: closes it.
class _Opened extends StatelessWidget {
  const _Opened({required this.timeline, required this.session});

  final HistoryTimeline timeline;
  final HistorySession session;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Padding(
          padding: EdgeInsetsDirectional.only(start: context.tokens.gap * 1.25),
          child: Text('${session.versions.length} saves', style: context.text.mutedSm),
        ),
      ),
      ChromeButton(
        key: Key('history-session-${session.latest.commit.id}'),
        icon: FLucideIcons.chevronDown,
        semanticsLabel: 'Show as one',
        onPress: () => timeline.toggle(session),
      ),
    ],
  );
}

/// "+6 −2", the signs saying what the colours do; "~" for a change that is not of words.
class AmountText extends StatelessWidget {
  const AmountText(this.amount, {super.key});

  final ChangeAmount amount;

  @override
  Widget build(BuildContext context) {
    final named = context.tokens.named, mono = context.text.mono;
    return Text.rich(
      semanticsLabel: amountWords(amount),
      TextSpan(
        style: mono,
        children: [
          if (amount.added > 0)
            TextSpan(
              text: '+${amount.added}',
              style: TextStyle(color: named.green),
            ),
          if (amount.added > 0 && amount.removed > 0) const TextSpan(text: ' '),
          if (amount.removed > 0)
            TextSpan(
              text: '−${amount.removed}',
              style: TextStyle(color: named.red),
            ),
          if (amount.other)
            TextSpan(
              text: '~',
              style: TextStyle(color: context.theme.colors.mutedForeground),
            ),
        ],
      ),
    );
  }
}

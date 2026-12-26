import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/design.dart';
import 'new_kinds.dart';
import 'new_tiles.dart';
import 'recent_notes.dart';
import 'recent_row.dart';

export 'new_kinds.dart' show HomeActions;

/// Home (internal FORUI L10): what it makes ([NewTiles]) when [actions] are given, then the recently
/// changed notes in the device's layout ([RecentNotes]: a list, a masonry, a grid; a new vault says
/// there are none, [NoNotesYet]), then [footer] (the shell passes the vault's status), in the notes'
/// column ([PageColumn]) with its margins. Scrolls with [controller], which the tab owns so it can keep
/// the place.
///
/// A [phone]'s Home is the sidebar's page too (internal 1079):
/// the shell gives the vault ([header], over the page, to its sides: it stays as the page scrolls)
/// and the library's sections ([sections], slivers after Recent); Recent is one row of cards
/// ([RecentRow]).
class HomePage extends ConsumerWidget {
  const HomePage({
    super.key,
    required this.controller,
    this.footer,
    this.actions,
    this.header,
    this.around,
    this.sections = const [],
    this.phone = false,
  });

  final ScrollController controller;
  final Widget? footer;
  final HomeActions? actions;
  final Widget? header;

  /// What stands between [header] and the page, around the page (a [phone]'s search, its field over it).
  final Widget Function(Widget page)? around;
  final List<Widget> sections;
  final bool phone;

  /// A section's title.
  static Widget title(BuildContext context, String text) => Padding(
    padding: EdgeInsets.only(top: context.tokens.gap, bottom: context.tokens.gap / 2),
    child: Semantics(header: true, child: Text(text, style: context.text.lg.semiBold)),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pad = context.tokens.padding;
    final empty = ref.watch(hasNoNotesProvider);
    final page = CustomScrollView(
      key: const Key('home-page'),
      controller: controller,
      slivers: [
        ...phone ? _phone(context, empty) : _wide(context, empty),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            pad,
            sections.isEmpty ? context.tokens.gap * 2 : 0,
            pad,
            pad + MediaQuery.paddingOf(context).bottom,
          ),
          sliver: SliverToBoxAdapter(child: PageColumn(child: footer ?? const SizedBox.shrink())),
        ),
      ],
    );
    if (header case final header?) {
      return _UnderHeader(header: header, page: around?.call(_UnderRule(page)) ?? _UnderRule(page));
    }
    return page;
  }

  List<Widget> _phone(BuildContext context, bool empty) {
    final pad = context.tokens.padding, gap = context.tokens.gap;
    if (empty) {
      return [
        SliverPadding(
          padding: EdgeInsets.symmetric(vertical: gap * 3),
          sliver: SliverToBoxAdapter(child: NoNotesYet(onNew: actions?.newNote)),
        ),
        ...sections,
      ];
    }
    return [
      SliverPadding(
        padding: EdgeInsets.only(top: gap / 2, bottom: gap * 1.5),
        sliver: SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap / 2,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: title(context, 'Recent'),
              ),
              RecentRow(inset: pad),
            ],
          ),
        ),
      ),
      ...sections,
    ];
  }

  List<Widget> _wide(BuildContext context, bool empty) {
    final pad = context.tokens.padding, gap = context.tokens.gap;
    final top = pad + MediaQuery.paddingOf(context).top;
    return [
      if (actions case final actions?) ...[
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pad, top, pad, 0),
          sliver: SliverToBoxAdapter(child: PageColumn(child: title(context, 'New'))),
        ),
        // The tiles' row runs a margin past the column (it scrolls sideways where they don't fit),
        // its first tile where the page's text starts.
        SliverPadding(
          padding: EdgeInsets.only(top: gap - NewTiles.lift),
          sliver: SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: PageColumn.maxWidth + 2 * pad),
                child: NewTiles(actions: actions, inset: pad),
              ),
            ),
          ),
        ),
      ],
      SliverPadding(
        padding: EdgeInsets.fromLTRB(pad, actions == null ? top : gap * 2 - NewTiles.lift, pad, 0),
        sliver: SliverToBoxAdapter(
          child: PageColumn(
            child: empty
                ? Padding(
                    padding: EdgeInsets.symmetric(vertical: gap * 4),
                    child: NoNotesYet(onNew: actions?.newNote),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: gap,
                    children: [
                      RecentTitle(title: title(context, 'Recent')),
                      const RecentNotes(),
                    ],
                  ),
          ),
        ),
      ),
    ];
  }
}

/// [page] under [header], which stays: its first row is the top band (internal 1092), right under the
/// status bar or in its row (internal 1096).
class _UnderHeader extends StatelessWidget {
  const _UnderHeader({required this.header, required this.page});

  final Widget header, page;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: EdgeInsets.only(top: TopBand.paddingOf(context).top, bottom: context.tokens.gap / 2),
        child: header,
      ),
      Expanded(
        child: MediaQuery.removePadding(context: context, removeTop: true, child: page),
      ),
    ],
  );
}

/// [page] with a line at its top once it has scrolled under what is over it.
class _UnderRule extends StatefulWidget {
  const _UnderRule(this.page);

  final Widget page;

  @override
  State<_UnderRule> createState() => _UnderRuleState();
}

class _UnderRuleState extends State<_UnderRule> {
  bool _scrolled = false;

  bool _follow(int depth, ScrollMetrics metrics) {
    if (depth != 0 || metrics.axis != Axis.vertical) return false;
    final scrolled = metrics.pixels > 1;
    if (scrolled != _scrolled) {
      outsideFrame(() {
        if (mounted) setState(() => _scrolled = scrolled);
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AnimatedOpacity(opacity: _scrolled ? 1 : 0, duration: Motion.light, child: const Rule()),
      Expanded(
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (n) => _follow(n.depth, n.metrics),
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (n) => _follow(n.depth, n.metrics),
            child: widget.page,
          ),
        ),
      ),
    ],
  );
}

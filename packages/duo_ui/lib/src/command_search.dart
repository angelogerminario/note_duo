import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'command_dialog.dart';
import 'command_filters.dart';
import 'command_grid.dart';
import 'command_rows.dart';
import 'empty_page.dart';
import 'menu_sheet.dart' show menusAreSheets;
import 'menu_style.dart';
import 'page_search.dart';
import 'rule.dart';
import 'search_box.dart';
import 'text_styles.dart';
import 'tokens.dart';
import 'touch.dart';
import 'whole_rows.dart';

/// What a search says when nothing is found.
String nothingFound(String query) => 'No results for “${query.trim()}”';

/// What the command dialog's frames have in them (command_dialog.dart): the search field, the
/// filters' chips, the rows. It closes its route, then runs what was picked. Over a [page] (a phone's
/// Home) it is part of it, as a sidebar's search is: the field stays, the page shows until something
/// is typed and again once it is cleared, and a pick leaves the words where they are.
class CommandSearch extends StatefulWidget {
  const CommandSearch({
    super.key,
    required this.hint,
    required this.results,
    this.debounce = commandDebounce,
    this.empty,
    this.emptyPicture,
    this.filters = const [],
    this.columns = false,
    this.fieldPadding,
    this.frame,
    this.controller,
    this.page,
    this.beside,
  });

  final String hint;
  final Stream<List<CommandGroup>> Function(String query) results;
  final Duration debounce;
  /// In place of the words for nothing found.
  final String? empty;

  /// Over [empty], where there is room for a page of it (a phone's search).
  final Widget? emptyPicture;
  final List<CommandFilter> filters;

  /// While nothing is typed, the groups side by side in columns ([CommandGrid]).
  final bool columns;
  final EdgeInsets? fieldPadding;

  /// What the field stands in, without the box of its own.
  final Widget Function(Widget field)? frame;

  /// What is typed, when its owner keeps it.
  final TextEditingController? controller;

  /// Under the field while nothing is typed.
  final Widget? page;

  /// Beside the rows: the active one's page.
  final CommandBeside? beside;

  @override
  State<CommandSearch> createState() => _CommandSearchState();
}

class _CommandSearchState extends State<CommandSearch> {
  late final _text = widget.controller ?? TextEditingController();
  final _field = RestingFocusNode();
  final _activeRow = GlobalKey();
  Timer? _timer;
  StreamSubscription<List<CommandGroup>>? _answer;
  String _typed = '';
  String _query = '';
  List<CommandGroup> _found = const [];
  bool _fresh = true, _done = false, _ran = false;
  int _active = 0;

  /// An arrow key moved the active row: a page's rows show which only then (a phone has no arrows).
  bool _arrows = false;

  /// The filter picked; null: all.
  String? _filter;

  bool get _inPage => widget.page != null;
  bool get _inColumns => widget.columns && _query.trim().isEmpty;

  /// The groups the filter leaves.
  List<CommandGroup> get _groups => [
    for (final g in _found)
      if (_shownOf(g) case final entries when entries.isNotEmpty) (label: g.label, entries: entries),
  ];

  List<CommandEntry> _shownOf(CommandGroup group) => [
    for (final e in group.entries)
      if (_filter == null ? !e.more : e.filters.contains(_filter)) e,
  ];

  int _count(CommandFilter filter) =>
      _found.fold(0, (sum, g) => sum + g.entries.where((e) => e.filters.contains(filter.id)).length);

  /// The filters that have something, and the one picked.
  List<CommandFilter> get _filters => [
    for (final f in widget.filters)
      if (f.id == _filter || _count(f) > 0) f,
  ];

  @override
  void initState() {
    super.initState();
    _text.addListener(_changed);
    _ask(_typed = _text.text);
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_answer?.cancel());
    _text.removeListener(_changed);
    if (widget.controller == null) _text.dispose();
    _field.dispose();
    super.dispose();
  }

  void _changed() {
    final typed = _text.text;
    if (typed == _typed) return; // the caret moved
    _typed = typed;
    _timer?.cancel();
    // The page comes back with the last letter gone, not a moment later.
    if (_inPage && typed.trim().isEmpty) return setState(() => _ask(typed));
    _timer = Timer(widget.debounce, () {
      _timer = null;
      _ask(typed);
    });
  }

  /// Asks for [query]'s rows; the old ones stay until the first answer.
  void _ask(String query) {
    _arrows = false;
    unawaited(_answer?.cancel());
    _query = query;
    _fresh = true;
    _done = false;
    if (query.trim().isEmpty) _filter = null;
    _answer = widget
        .results(query)
        .listen(
          (groups) {
            if (!mounted) return;
            setState(() {
              if (_fresh) {
                _found = groups;
                _active = 0;
                _fresh = false;
              } else {
                _found = [..._found, ...groups];
              }
            });
          },
          onError: (Object _) {},
          onDone: () {
            if (!mounted) return;
            setState(() {
              if (_fresh) {
                _found = const [];
                _active = 0;
                _fresh = false;
              }
              _done = true;
            });
          },
        );
  }

  /// Escape: closes the dialog; in a page the words go, then the focus.
  void _escape() {
    if (!_inPage) return Navigator.of(context).pop();
    _typed.isEmpty ? _field.unfocus() : _text.clear();
  }

  void _pick(String? filter) => setState(() {
    _filter = filter;
    _active = 0;
  });

  /// Tab: the next filter, after the last all of them again.
  void _nextFilter(int by) {
    final ids = [null, for (final f in _filters) f.id];
    if (ids.length < 2) return;
    _pick(ids[(ids.indexOf(_filter) + by) % ids.length]);
  }

  void _move(int dx, int dy) {
    final groups = _groups;
    final next = _inColumns
        ? CommandGrid(groups).next(_active, dx, dy)
        : CommandGrid.list(groups).next(_active, dx, dy);
    if (next == null) return;
    setState(() {
      _active = next;
      _arrows = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _activeRow.currentContext;
      if (row == null || !row.mounted) return;
      unawaited(
        Scrollable.ensureVisible(row, alignmentPolicy: dx + dy > 0 ? .keepVisibleAtEnd : .keepVisibleAtStart),
      );
    });
  }

  /// Closes the dialog, then runs [entry] (the active row when null). Once: ↵ on a hardware
  /// keyboard and the soft keyboard's Go don't both run it.
  void _run([CommandEntry? entry]) {
    final entries = [for (final g in _groups) ...g.entries];
    final chosen = entry ?? (_active < entries.length ? entries[_active] : null);
    if (chosen == null || _ran) return;
    _ran = true;
    if (_inPage) {
      _field.unfocus();
      setState(() {}); // a frame, after which the next pick runs
      WidgetsBinding.instance.addPostFrameCallback((_) => _ran = false);
    } else {
      Navigator.of(context).pop();
    }
    chosen.onPress();
  }

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final filters = _query.trim().isEmpty ? const <CommandFilter>[] : _filters;
    final rows = _inPage ? pageRowPlaces(context, widget.fieldPadding?.left ?? gap) : null;
    final field = SearchBox(
      key: const Key('command-field'),
      control: .managed(controller: _text),
      focusNode: _field,
      autofocus: !_inPage,
      onTapOutside: _inPage ? (_) => _field.unfocus() : null,
      hint: widget.hint,
      bare: widget.frame != null,
      fontSize: rows?.text,
      // A page's × clears it too.
      clearable: context.isTouch && !_inPage,
      textInputAction: .go,
      onSubmit: (_) => _run(),
    );
    final framed = widget.frame?.call(field) ?? field;
    final row = Padding(
      padding: widget.fieldPadding ?? EdgeInsets.all(gap),
      child: _inPage ? PageSearch(focus: _field, text: _text, field: framed) : framed,
    );
    final chips = filters.isEmpty
        ? null
        : CommandFilterRow(
            filters: [for (final f in filters) (filter: f, count: _count(f))],
            picked: _filter,
            onPick: _pick,
            edge: _inPage ? widget.fieldPadding?.left : null,
            says: widget.beside == null,
          );
    if (widget.page case final page?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Only the field's: the page keeps its own keys.
          _keys(filters, row),
          Expanded(child: _overPage(context, page, chips)),
        ],
      );
    }
    final beside = widget.beside;
    return _keys(
      filters,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row,
          if (beside == null) ?chips,
          if (widget.frame == null) const Rule(),
          Expanded(child: beside == null ? _rows(context) : _twoSides(context, chips, beside)),
        ],
      ),
    );
  }

  /// The chips and the rows, the active row's page at their right.
  Widget _twoSides(BuildContext context, Widget? chips, CommandBeside beside) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        flex: 9,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (chips != null)
              Padding(
                padding: EdgeInsets.only(top: context.tokens.gap),
                child: chips,
              ),
            Expanded(child: _rows(context)),
          ],
        ),
      ),
      const Rule(vertical: true),
      Expanded(
        flex: 11,
        child: KeyedSubtree(
          key: const Key('command-beside'),
          child: beside(
            context,
            [for (final g in _groups) ...g.entries].elementAtOrNull(_active)?.about,
          ),
        ),
      ),
    ],
  );

  /// [page], and once something is typed the rows in its place; it keeps its scroll meanwhile.
  Widget _overPage(BuildContext context, Widget page, Widget? chips) {
    final away = _typed.trim().isNotEmpty;
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: away,
          child: ExcludeFocus(excluding: away, child: page),
        ),
        if (away)
          // The rows' scrolling isn't the page's.
          NotificationListener<Notification>(
            onNotification: (n) => n is ScrollNotification || n is ScrollMetricsNotification,
            child: Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ?chips,
                  Expanded(child: _rows(context)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _keys(List<CommandFilter> filters, Widget child) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(0, -1),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(0, 1),
        if (_inColumns && _typed.isEmpty) ...{
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _move(-1, 0),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => _move(1, 0),
        },
        if (filters.isNotEmpty) ...{
          const SingleActivator(LogicalKeyboardKey.tab): () => _nextFilter(1),
          const SingleActivator(LogicalKeyboardKey.tab, shift: true): () => _nextFilter(-1),
        },
        const SingleActivator(LogicalKeyboardKey.enter): _run,
        const SingleActivator(LogicalKeyboardKey.enter, alt: true): _run,
        const SingleActivator(LogicalKeyboardKey.numpadEnter): _run,
        const SingleActivator(LogicalKeyboardKey.escape): _escape,
      },
      child: child,
    );
  }

  Widget _rows(BuildContext context) {
    final gap = context.tokens.gap, groups = _groups;
    if (groups.isEmpty) {
      if (!_done || _query.trim().isEmpty) return const SizedBox.shrink();
      final empty = widget.empty ?? nothingFound(_query);
      return switch (widget.emptyPicture) {
        null => Center(child: Text(empty, style: context.text.mutedSm)),
        final picture => EmptyPage(picture: picture, title: empty),
      };
    }
    // Each group's first row's place among all rows.
    final starts = <int>[];
    var count = 0;
    for (final group in groups) {
      starts.add(count);
      count += group.entries.length;
    }
    Widget group(int g, {int columns = 1}) => CommandRows(
      group: groups[g],
      start: starts[g],
      active: _inPage && !_arrows ? -1 : _active,
      ruled: _inPage,
      anchor: _activeRow,
      columns: columns,
      onPress: _run,
      labelInset: _inPage ? 0 : null,
    );
    final grid = _inColumns ? CommandGrid(groups) : null;
    final pair = grid?.pairs ?? false;
    // In a page all of it is on the field's edge.
    final side = _inPage ? widget.fieldPadding?.left ?? gap : gap;
    final list = SingleChildScrollView(
      padding:
          EdgeInsets.symmetric(horizontal: side, vertical: gap) +
          EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: FItemGroupStyleData(
        style: _inPage ? pageRowsStyle(context, side) : popoverGroupStyle(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap,
          children: [
            if (pair) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: gap,
                children: [
                  Expanded(child: group(0)),
                  Expanded(child: group(1)),
                ],
              ),
              const Rule(),
            ],
            for (var g = pair ? 2 : 0; g < groups.length; g++)
              group(g, columns: grid == null ? 1 : CommandGrid.columns),
          ],
        ),
      ),
    );
    // A page's and a phone's rows run under the screen's bottom; a box's end on a whole one.
    return _inPage || menusAreSheets(context) ? list : WholeRows(child: list);
  }
}

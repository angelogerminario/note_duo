import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

import '../../design/design.dart';
import '../../editor/document/note_document.dart';
import 'outline_headings.dart';

/// The outline of an open note (forui's look, internal FORUI L9): a "Levels" slider when it has more than
/// one, its headings as ghost buttons on a rail indented by level, the one the caret is under
/// marked and kept in view. A tap puts the caret there and scrolls the note to it; [onJumped]
/// follows (a compact window shows the page again).
class OutlinePanel extends ConsumerStatefulWidget {
  const OutlinePanel({super.key, required this.document, this.onJumped});

  final NoteDocument document;
  final VoidCallback? onJumped;

  @override
  ConsumerState<OutlinePanel> createState() => _OutlinePanelState();
}

class _OutlinePanelState extends ConsumerState<OutlinePanel> {
  final _list = ListController(), _scroll = ScrollController();
  int? _scrolledTo;
  String? _text;
  List<OutlineHeading> _headings = const [];

  /// What the last build showed.
  late ({List<OutlineHeading> shown, int levels, int top, int? current}) _view;

  @override
  void initState() {
    super.initState();
    widget.document.addListener(_changed);
  }

  @override
  void didUpdateWidget(OutlinePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.document == widget.document) return;
    oldWidget.document.removeListener(_changed);
    widget.document.addListener(_changed);
    _scrolledTo = null;
  }

  @override
  void dispose() {
    widget.document.removeListener(_changed);
    _list.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// At each key and caret move: built again only when it would look another way. Where the headings
  /// start isn't seen: kept in [_view] for the next tap.
  void _changed() {
    final was = _view;
    _view = _viewNow(ref.read(outlineDepthProvider));
    if (was.levels != _view.levels ||
        was.top != _view.top ||
        was.current != _view.current ||
        !_sameLook(was.shown, _view.shown)) {
      setState(() {});
    }
  }

  static bool _sameLook(List<OutlineHeading> a, List<OutlineHeading> b) =>
      identical(a, b) ||
      a.length == b.length &&
          Iterable<int>.generate(a.length).every((i) => a[i].level == b[i].level && a[i].text == b[i].text);

  ({List<OutlineHeading> shown, int levels, int top, int? current}) _viewNow(int depth) {
    final doc = widget.document.doc;
    if (!identical(doc.text, _text)) {
      _text = doc.text;
      _headings = outlineOf(doc);
    }
    return outlineView(_headings, depth: depth, caret: doc.selection.head);
  }

  void _keepInView(int? current) {
    if (current == _scrolledTo) return;
    _scrolledTo = current;
    if (current == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_list.isAttached || !_scroll.hasClients || current >= _list.numberOfItems) return;
      _list.jumpToItem(index: current, scrollController: _scroll, alignment: 0.5);
    });
  }

  @override
  Widget build(BuildContext context) {
    final stored = ref.watch(outlineDepthProvider);
    final view = _view = _viewNow(stored);
    _keepInView(view.current);
    return Column(
      key: const Key('outline-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: context.tokens.gap,
      children: [
        if (view.levels > 1)
          _Levels(
            depth: math.min(stored, view.levels),
            levels: view.levels,
            onChanged: (d) =>
                ref.read(outlineDepthProvider.notifier).choose(d == view.levels ? OutlineDepth.all : d),
          ),
        if (_headings.isEmpty)
          Text('No headings in this note', style: context.text.mutedSm)
        else
          Flexible(
            child: SuperListView.builder(
              listController: _list,
              controller: _scroll,
              padding: EdgeInsets.only(bottom: sideListEnd(context, context.tokens.padding)),
              itemCount: view.shown.length,
              itemBuilder: (context, i) => _OutlineRow(
                heading: view.shown[i],
                indent: view.shown[i].level - view.top,
                current: i == view.current,
                onPressed: () {
                  if (i < _view.shown.length) widget.document.reveal(_view.shown[i].offset);
                  widget.onJumped?.call();
                },
              ),
            ),
          ),
      ],
    );
  }
}

/// "Levels": forui's slider with a mark per heading level the note has.
class _Levels extends StatelessWidget {
  const _Levels({required this.depth, required this.levels, required this.onChanged});

  final int depth, levels;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final steps = levels - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.gap / 2,
      children: [
        DefaultTextStyle.merge(
          style: context.text.mutedSm,
          child: Row(
            children: [
              const Expanded(child: Text('Levels')),
              Text(depth == levels ? 'All' : '$depth of $levels'),
            ],
          ),
        ),
        FSlider(
          key: const Key('outline-levels'),
          control: .liftedDiscrete(
            value: FSliderValue(max: (depth - 1) / steps),
            onChange: (v) {
              final d = (v.max * steps).round() + 1;
              if (d != depth) onChanged(d);
            },
          ),
          marks: [for (var i = 0; i <= steps; i++) FSliderMark(value: i / steps)],
          // The label above says the level: no percentage tooltip.
          tooltipControls: const .disabled(),
          semanticFormatterCallback: (v) => '${(v.max * steps).round() + 1} of $levels',
          semanticValueFormatterCallback: (v) => '${(v * steps).round() + 1} of $levels',
        ),
      ],
    );
  }
}

/// One heading on the rail: the rail thickens and takes the primary colour at the current one.
class _OutlineRow extends StatelessWidget {
  const _OutlineRow({
    required this.heading,
    required this.indent,
    required this.current,
    required this.onPressed,
  });

  final OutlineHeading heading;
  final int indent;
  final bool current;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    // A wrapped heading needs more than forui's button line height of 1.
    final style = switch ((current, indent)) {
      (true, _) => const TextStyle(fontWeight: FontWeight.w600, height: 1.4),
      (_, 0) => const TextStyle(fontWeight: FontWeight.w500, height: 1.4),
      _ => TextStyle(color: colors.mutedForeground, height: 1.4),
    };
    return Stack(
      children: [
        PositionedDirectional(
          start: 0,
          top: 0,
          bottom: 0,
          width: 3,
          child: Center(
            child: Container(
              width: current ? 3 : 1,
              decoration: BoxDecoration(
                color: current ? colors.primary : colors.border,
                borderRadius: BorderRadius.all(context.tokens.capsule(3)),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsetsDirectional.only(start: 3 + 12 * context.tokens.scaling * indent),
          child: FButton(
            variant: .ghost,
            size: .sm,
            mainAxisAlignment: .start,
            onPress: onPressed,
            child: Expanded(
              child: Text(
                heading.text.isEmpty ? 'Untitled heading' : heading.text,
                maxLines: 2,
                style: style,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

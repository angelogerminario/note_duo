import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../design/design.dart';

/// One row of a suggestion menu (a template of the slash menu, a note, a tag).
final class Suggestion {
  const Suggestion(this.title, this.icon, {this.section, this.detail});

  final String title;
  final IconData icon;

  /// Rows of one section follow each other under its header.
  final String? section;

  /// Muted text at the row's end (a path, a count).
  final String? detail;
}

/// The list under (or over) the caret that offers [items], on forui's popover surface: each
/// section's rows an `FItemGroup` under a muted label (the command dialog's look), [selected]
/// filled (what Return inserts) and kept in view. It never takes focus: the keyboard stays with the
/// note.
class SuggestionMenu extends StatefulWidget {
  const SuggestionMenu({
    super.key,
    required this.items,
    required this.selected,
    required this.onChoose,
    this.maxHeight = 320,
  });

  static const width = 260.0;

  final List<Suggestion> items;
  final int selected;
  final ValueChanged<int> onChoose;
  final double maxHeight;

  @override
  State<SuggestionMenu> createState() => _SuggestionMenuState();
}

class _SuggestionMenuState extends State<SuggestionMenu> {
  final _selectedRow = GlobalKey();

  @override
  void didUpdateWidget(SuggestionMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected || oldWidget.items != widget.items) {
      final down = oldWidget.items == widget.items && widget.selected > oldWidget.selected;
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(down: down));
    }
  }

  void _reveal({required bool down}) {
    final row = _selectedRow.currentContext;
    if (!mounted || row == null || !row.mounted) return;
    unawaited(Scrollable.ensureVisible(row, alignmentPolicy: down ? .keepVisibleAtEnd : .keepVisibleAtStart));
  }

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    // The rows in runs of one section each.
    final runs = <(String?, List<int>)>[];
    for (final (i, item) in widget.items.indexed) {
      if (runs.isEmpty || runs.last.$1 != item.section) runs.add((item.section, []));
      runs.last.$2.add(i);
    }
    final decoration = context.theme.popoverStyle.decoration;
    return ExcludeFocus(
      child: DecoratedBox(
        decoration: decoration,
        child: ConstrainedBox(
          constraints: BoxConstraints.tightFor(
            width: SuggestionMenu.width * context.tokens.scaling,
          ).copyWith(maxHeight: widget.maxHeight),
          // Rows scrolling out stay inside the border ring (forui's popovers clip the same way).
          child: ClipPath(
            clipper: _InsideBorder(decoration, Directionality.of(context)),
            child: SingleChildScrollView(
              padding: EdgeInsets.all(gap / 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: gap / 2,
                children: [
                  for (final (section, rows) in runs) ...[
                    if (section != null)
                      Padding(
                        padding: EdgeInsetsDirectional.fromSTEB(gap, gap / 2, gap, 0),
                        child: Text(section, style: context.text.mutedXs.medium),
                      ),
                    ItemGroup(children: [for (final i in rows) _row(i, widget.items[i])]),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  FItemMixin _row(int i, Suggestion item) => _Row(
    key: i == widget.selected ? _selectedRow : null,
    index: i,
    item: item,
    selected: i == widget.selected,
    onPress: () => widget.onChoose(i),
  );
}

class _Row extends StatelessWidget with FItemMixin {
  const _Row({
    super.key,
    required this.index,
    required this.item,
    required this.selected,
    required this.onPress,
  });

  final int index;
  final Suggestion item;
  final bool selected;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) => FItem(
    key: ValueKey('suggestion $index'),
    selected: selected,
    prefix: Icon(item.icon),
    title: Text(item.title, overflow: TextOverflow.ellipsis, maxLines: 1),
    details: item.detail == null ? null : Text(item.detail!, overflow: TextOverflow.ellipsis),
    onPress: onPress,
  );
}

/// The inside of a decoration's border: a shape's inner path, else the decoration's own clip.
class _InsideBorder extends CustomClipper<Path> {
  const _InsideBorder(this.decoration, this.direction);

  final Decoration decoration;
  final TextDirection direction;

  @override
  Path getClip(Size size) => switch (decoration) {
    ShapeDecoration(:final shape) => shape.getInnerPath(Offset.zero & size, textDirection: direction),
    final other => other.getClipPath(Offset.zero & size, direction),
  };

  @override
  bool shouldReclip(_InsideBorder old) => old.decoration != decoration || old.direction != direction;
}

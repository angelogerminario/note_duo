import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../model/editor_doc.dart';
import 'editor_styles.dart';
import 'task_box.dart';

/// What a block's gutter asks of the editor.
abstract interface class GutterHost {
  EditorStyles get styles;

  /// Whether the note can change (a checkbox does nothing in a read-only note).
  bool get canEdit;

  /// Sets the state of the task in block [id] (`' '`, `x`, `/`, …); the selection stays.
  void setTaskState(int id, String state);
}

/// The widgets left of a block's text, on its first line: a list item's bullet or number, a
/// task's checkbox (internal EDITOR §2: prefixes are drawn as widgets, the caret skips them).
abstract final class BlockGutter {
  /// The gutter of [block], or null when it has none. [key] goes on a task's box (the editor
  /// finds its place for the finger-sized tap target). [width]: its list's (`ListGutters`).
  /// [footnote]: a definition's, whose number it shows.
  static Widget? of(
    EditorBlock block,
    TextStyle style,
    TextScaler scaler,
    GutterHost host,
    double width, {
    Key? key,
    Footnote? footnote,
  }) {
    final b = block.block;
    final e = host.styles;
    final line = e.lineHeight(style, scaler);
    return switch (b.kind) {
      BlockKind.bullet => GutterCell(
        width: width,
        height: line,
        child: BulletDot(styles: e),
      ),
      BlockKind.ordered => GutterCell(
        width: width,
        height: line,
        alignment: AlignmentDirectional.centerEnd,
        padding: e.numberGap,
        child: Text(b.marker ?? '', style: e.listNumber, textScaler: scaler, maxLines: 1, softWrap: false),
      ),
      BlockKind.task => GutterCell(
        key: key,
        width: width,
        height: line,
        // On the text's own edge, as the paragraphs above and under it.
        alignment: AlignmentDirectional.centerStart,
        child: TaskBox(
          state: b.taskState ?? ' ',
          styles: e,
          onState: host.canEdit ? (state) => host.setTaskState(block.id, state) : null,
        ),
      ),
      BlockKind.footnote => GutterCell(
        width: width,
        height: line,
        alignment: AlignmentDirectional.centerEnd,
        padding: e.numberGap,
        child: Text(
          footnote == null ? '${b.label}.' : '${footnote.number}.',
          style: e.listNumber,
          textScaler: scaler,
          maxLines: 1,
          softWrap: false,
        ),
      ),
      _ => null,
    };
  }
}

/// The gutter's room on a block's first line: at least [width] wide, a line high.
class GutterCell extends StatelessWidget {
  const GutterCell({
    super.key,
    required this.width,
    required this.height,
    required this.child,
    this.alignment = Alignment.center,
    this.padding = 0,
  });

  final double width, height, padding;
  final AlignmentGeometry alignment;
  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(minWidth: width, minHeight: height, maxHeight: height),
    child: Padding(
      padding: EdgeInsetsDirectional.only(end: padding),
      child: Align(alignment: alignment, widthFactor: 1, child: child),
    ),
  );
}

/// A bullet list item's dot.
class BulletDot extends StatelessWidget {
  const BulletDot({super.key, required this.styles});

  final EditorStyles styles;

  @override
  Widget build(BuildContext context) => Container(
    width: styles.bulletSize,
    height: styles.bulletSize,
    decoration: BoxDecoration(color: styles.dim, shape: BoxShape.circle),
  );
}

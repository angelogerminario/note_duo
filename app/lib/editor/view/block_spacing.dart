import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../model/editor_doc.dart';
import 'callout_view.dart';
import 'editor_styles.dart';

/// The room a block has on the page besides its text and its card's own.
@immutable
class BlockSpace {
  const BlockSpace({this.above = 0, this.inner = 0, this.line = 1});

  static const none = BlockSpace();

  /// Over the whole block, its callout's card or quote's bar too.
  final double above;

  /// Over a heading's or a task's text, inside its quotes.
  final double inner;

  /// An empty line's height, as a part of its text's.
  final double line;

  /// [style] with its lines [line] high.
  TextStyle styleOf(TextStyle style) =>
      line == 1 ? style : style.copyWith(height: (style.height ?? 1.6) * line);

  @override
  bool operator ==(Object other) =>
      other is BlockSpace && other.above == above && other.inner == inner && other.line == line;

  @override
  int get hashCode => Object.hash(above, inner, line);

  @override
  String toString() => 'BlockSpace(above $above, inner $inner, line $line)';
}

/// The page's vertical rhythm, from the sizes in [EditorStyles]: an empty line is lower than a line
/// of text, lower still between a heading and what it opens; a card or a heading typed right
/// against a line has the room an empty line would give it, so there is the same gap around every
/// card. No line moves as the caret comes in; only the empty line being [written] is a line of text.
class BlockSpacing {
  BlockSpacing(
    this.blocks,
    this.styles,
    TextScaler scaler, {
    required this.hidden,
    required this.cards,
    this.written,
  }) : _blank = styles.blankLine(scaler);

  final List<EditorBlock> blocks;
  final EditorStyles styles;

  /// The blocks not drawn (folded, under a chart), and those on callouts' cards.
  final Set<int> hidden;
  final Map<int, CalloutLevels> cards;

  /// The block being written: an edit left the caret in it.
  final int? written;
  final double _blank;

  BlockSpace of(int i) {
    final b = blocks[i].block;
    final above = _next(i, -1);
    if (_empty(i)) {
      final opens = above != null && blocks[above].kind == BlockKind.heading && !_empty(_next(i, 1)!);
      return BlockSpace(line: opens ? EditorStyles.blankUnderHeading : EditorStyles.blank);
    }
    // An empty line inside a quote or a callout (a quote's last one is being written).
    if (b.kind == BlockKind.quote && blocks[i].fieldText.trim().isEmpty) {
      final below = _next(i, 1);
      final inside = i != written && below != null && blocks[below].block.quoteLevel >= b.quoteLevel;
      return inside ? const BlockSpace(line: EditorStyles.blank) : BlockSpace(above: _over(i, above));
    }
    return BlockSpace(
      above: _over(i, above),
      inner: switch (b.kind) {
        _ when above == null => 0,
        BlockKind.heading => styles.headingTop(b.headingLevel),
        // Two tasks' boxes, nearly a line high each, would touch.
        BlockKind.task when blocks[above].kind == BlockKind.task => styles.taskGap,
        _ => 0,
      },
    );
  }

  /// Whether [i] is drawn as an empty line. The one being [written] and the note's last, where it goes
  /// on, are lines of text already: nothing moves with their first letter (internal 2062).
  bool _empty(int i) => blocks[i].kind == BlockKind.blank && i != written && _next(i, 1) != null;

  /// What stands for an empty line between [i] and the block [above] it, where neither is one and
  /// a card or a heading needs it.
  double _over(int i, int? above) {
    if (above == null) return 0;
    final a = blocks[above].block, b = blocks[i].block;
    if (_empty(above) || a.kind == BlockKind.rule || a.quoteLevel > 0 && b.quoteLevel > 0) return 0;
    final heading = b.kind == BlockKind.heading && a.kind != BlockKind.heading;
    return heading || _card(above, bottom: true) || _card(i, bottom: false) ? _blank : 0;
  }

  /// Whether the block's [bottom] (or top) edge is a card's.
  bool _card(int i, {required bool bottom}) {
    final b = blocks[i].block;
    if (cards[i]?[1] case final edges?) return bottom ? edges.bottom : edges.top;
    if (b.quoteLevel > 0) return false;
    return b.kind.isWhole || b.kind == BlockKind.paragraph && _embed.hasMatch(blocks[i].fieldText);
  }

  /// A line that is an embed or a picture, no words around it.
  static bool isEmbed(EditorBlock b) =>
      (b.kind == BlockKind.paragraph || b.kind == BlockKind.quote) && _embed.hasMatch(b.fieldText);

  static final _embed = RegExp(r'^\s*!\[(?:\[[^\[\]]+\]\]|[^\[\]]*\]\([^()]*\))\s*$');

  /// The nearest block drawn before [i] ([step] −1) or after it (1); null: none.
  int? _next(int i, int step) {
    for (var k = i + step; k >= 0 && k < blocks.length; k += step) {
      if (!hidden.contains(k)) return k;
    }
    return null;
  }
}

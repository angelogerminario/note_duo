import 'package:duo_ui/duo_ui.dart' show FLucideIcons;
import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/callouts.dart';
import '../model/editor_doc.dart';
import 'display_builder.dart';
import 'editor_styles.dart';
import 'properties_fold.dart' show PropertiesFold;

/// Where a callout header's title starts in its field (`[!type]± ` skipped); the field's
/// length when it has none.
int calloutTitleStart(String field) {
  final close = field.indexOf(']');
  var at = close < 0 ? 0 : close + 1;
  if (at < field.length && (field[at] == '+' || field[at] == '-')) at++;
  while (at < field.length && field[at] == ' ') {
    at++;
  }
  return at;
}

/// A callout header's fold mark: `+` (open), `-` (folded) or null (can't fold).
String? calloutFold(String field) {
  final close = field.indexOf(']');
  if (close < 0 || close + 1 >= field.length) return null;
  final c = field[close + 1];
  return c == '+' || c == '-' ? c : null;
}

/// `[!type]±` away from the caret: the type's icon, and its name when there is no title
/// (internal EDITOR §6, Obsidian's look).
Replacement calloutMarker(SourceBlock b, String field, TextStyle style, EditorStyles e) {
  final at = calloutTitleStart(field);
  final type = b.calloutType ?? 'note';
  final look = calloutStyle(type, e.named);
  final size = style.fontSize ?? 17;
  return (
    from: 0,
    to: at,
    widget: Padding(
      padding: EdgeInsets.only(right: e.gap * 0.75),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(look.icon, size: size, color: look.color),
          if (at == field.length) ...[
            SizedBox(width: e.gap * 0.75),
            Text(type[0].toUpperCase() + type.substring(1), style: style),
          ],
        ],
      ),
    ),
  );
}

/// The chevron after a foldable callout's title: down when open, right when folded.
class FoldChevron extends StatelessWidget {
  const FoldChevron({super.key, required this.folded, required this.color, required this.size});

  final bool folded;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) =>
      Icon(folded ? FLucideIcons.chevronRight : FLucideIcons.chevronDown, size: size, color: color);
}

/// Where a block sits on its callout's card: the header's slice draws the card's top edge,
/// the last line shown its bottom one (a folded callout's header both). `type` is the
/// callout's (`note` when it has none): the card is tinted with its colour.
typedef CalloutEdges = ({bool top, bool bottom, String type});

/// A block's callout cards by quote level (1 = the outermost `>`): each level of a quoted
/// block is a card's slice, or a plain quote bar where it has none. A callout inside a quote
/// is a card inside the quote's bar; one inside a callout, a card on its card.
typedef CalloutLevels = Map<int, CalloutEdges>;

/// The blocks drawn on callouts' cards (a callout at any quote level and the lines quoted
/// under it, at least as deep), by index; [hidden] blocks (folded bodies) are skipped. One
/// pass over the note.
Map<int, CalloutLevels> calloutCards(List<EditorBlock> blocks, {Set<int> hidden = const {}}) {
  final cards = <int, CalloutLevels>{};
  final open = <int, int>{}; // a card's level → its last block shown
  final types = <int, String>{}; // a card's level → its callout's type
  // The cards at [level] and deeper end at their last block shown.
  void close(int level) {
    for (final l in open.keys.where((l) => l >= level).toList()) {
      final last = open.remove(l)!;
      final slice = cards[last]![l]!;
      cards[last]![l] = (top: slice.top, bottom: true, type: slice.type);
    }
  }

  for (var i = 0; i < blocks.length; i++) {
    final b = blocks[i].block;
    final header = b.kind == BlockKind.calloutHeader;
    // A header starts a card at its level; any other line ends the cards deeper than it.
    close(header ? b.quoteLevel : b.quoteLevel + 1);
    if (hidden.contains(i)) continue;
    if (header) {
      open[b.quoteLevel] = i;
      types[b.quoteLevel] = b.calloutType ?? 'note';
    }
    if (open.isEmpty) continue;
    cards[i] = {
      for (final l in open.keys) l: (top: header && l == b.quoteLevel, bottom: false, type: types[l]!),
    };
    for (final l in open.keys) {
      open[l] = i;
    }
  }
  close(0);
  return cards;
}

/// Which callouts are folded, for this editing session only: never written to the note, so a note
/// opened afresh follows each callout's `+`/`-`.
class CalloutFolds {
  final _toggled = <int, bool>{};

  /// Whether the properties' rows are unfolded ([PropertiesFold]): folded at first.
  bool propertiesOpen = false;

  /// Whether [b] is folded; null when it can't fold.
  bool? folded(EditorBlock b) {
    if (b.kind != BlockKind.calloutHeader) return null;
    final fold = calloutFold(b.fieldText);
    if (fold == null) return null;
    return _toggled[b.id] ?? fold == '-';
  }

  void toggle(EditorBlock b) {
    if (b.kind == BlockKind.frontmatter) {
      propertiesOpen = !propertiesOpen;
    } else if (folded(b) case final f?) {
      _toggled[b.id] = !f;
    }
  }

  /// Indices of the blocks inside folded callouts; a body holding [caretIndex] shows.
  Set<int> hidden(List<EditorBlock> blocks, int caretIndex) {
    final out = <int>{};
    for (var i = 0; i < blocks.length; i++) {
      if (folded(blocks[i]) != true) continue;
      final level = blocks[i].block.quoteLevel;
      var end = i + 1;
      while (end < blocks.length && _inside(blocks[end].block, level)) {
        end++;
      }
      if (caretIndex <= i || caretIndex >= end) out.addAll([for (var k = i + 1; k < end; k++) k]);
      i = end - 1;
    }
    return out;
  }

  static bool _inside(SourceBlock b, int level) =>
      b.quoteLevel >= level && !(b.kind == BlockKind.calloutHeader && b.quoteLevel == level);
}

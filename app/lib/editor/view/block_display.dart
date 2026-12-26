import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/callouts.dart';
import '../../design/text_marks.dart';
import '../../renderers/code_highlighter.dart';
import '../model/editor_doc.dart';
import '../model/editor_link.dart';
import 'callout_view.dart';
import 'display_builder.dart';
import 'editor_styles.dart';
import 'inline_display.dart';
import 'task_chips.dart';
import 'whole_display.dart';

/// The matches of the page's find in one block: their field ranges, and which of them is the
/// match shown (−1: none in this block), which grows with `pop` (`FoundPop`).
typedef BlockFound = ({List<FieldRange> ranges, int current, Animation<double> pop});

/// A range of a block's field text (the selection or the IME's composing range).
@immutable
class FieldRange {
  const FieldRange(this.from, this.to, {this.pastEnd = false});

  final int from, to;

  /// The selection goes on after this block (painted to the right edge).
  final bool pastEnd;

  @override
  bool operator ==(Object other) =>
      other is FieldRange && other.from == from && other.to == to && other.pastEnd == pastEnd;

  @override
  int get hashCode => Object.hash(from, to, pastEnd);
}

/// The text drawn for a block and the map between its offsets and the field's (internal EDITOR §2:
/// a block is drawn from its source with replaced ranges; offsets stay source offsets).
class BlockDisplay {
  BlockDisplay(
    this.span,
    this.toField,
    this.toDisplay, {
    this.links = const [],
    this.under = const [],
    this.marks = const [],
  });

  /// Shows [span] as it is: display offsets are field offsets.
  BlockDisplay.raw(this.span)
    : toField = _same,
      toDisplay = _same,
      links = const [],
      under = const [],
      marks = const [];

  final InlineSpan span;
  final int Function(int display) toField;
  final int Function(int field) toDisplay;

  /// The links drawn, in field offsets (taps open them).
  final List<EditorLink> links;

  /// What the caret's block draws under its text: its embeds' cards.
  final List<Widget> under;

  /// The marks painted behind the text ([MarkedText]), in display offsets.
  final List<MarkedRange> marks;

  static int _same(int offset) => offset;
}

/// The style of a block's text.
TextStyle blockStyle(SourceBlock b, EditorStyles e, {required bool active}) => switch (b.kind) {
  BlockKind.heading => e.heading(b.headingLevel),
  BlockKind.task when !active && _done(b.taskState) => e.body.copyWith(
    color: e.dim,
    decoration: TextDecoration.lineThrough,
  ),
  BlockKind.calloutHeader => e.body.copyWith(
    fontWeight: FontWeight.w600,
    color: calloutStyle(b.calloutType ?? 'note', e.named).color,
  ),
  _ when b.kind.isWhole => e.mono,
  _ => e.body,
};

/// Done and cancelled tasks are struck through (Obsidian strikes `x`).
bool _done(String? state) => state == 'x' || state == 'X' || state == '-';

/// What a block draws (internal EDITOR §2). The caret's block ([active]) shows its source with the
/// markers dimmed; elsewhere a heading hides its `#`s (a closing run too), inline markers are
/// hidden and a task shows its Tasks fields as badges, a callout its icon, a whole block its
/// rendering ([code] highlights).
BlockDisplay blockDisplay(
  EditorBlock block,
  TextStyle style,
  EditorStyles e, {
  required bool active,
  FieldRange? composing,
  LocalDate? today,
  CodeHighlighter? code,
  EmbedBuilder? embed,
  LinkRefs? refs,
  Footnotes? footnotes,
  TextScaler scaler = TextScaler.noScaling,
  MissingLink? missing,
  EditorLink? hovered,
}) {
  final text = block.fieldText;
  final b = block.block;
  if (!active && b.kind.isWhole) {
    if (wholeDisplay(block, style, e, code) case final d?) return d;
  }
  if (!active && refs != null && refs.defines(b)) {
    final d = refs.destinationOn(b);
    return _definition(text, style, e, d == null ? null : (at: d.range.shift(-block.fieldStart), url: d.url));
  }
  final callout = !active && b.kind == BlockKind.calloutHeader && text.startsWith('[!');
  final replacements = <Replacement>[
    if (b.kind == BlockKind.task && !active)
      ...taskFieldBadges(text, open: TaskStatus.of(b.taskState ?? ' ').isOpen, today: today),
    if (callout) calloutMarker(b, text, style, e),
  ];
  final builder = DisplayBuilder(
    text,
    style,
    composing: active ? composing : null,
    replacements: replacements,
  );
  var start = 0, end = text.length;
  if (callout) {
    start = calloutTitleStart(text);
    builder.draw(0, start, style);
  }
  if (b.kind == BlockKind.heading) {
    start = b.prefixLength.clamp(0, text.length);
    end = headingTextEnd(text, start, text.length);
    if (active) {
      builder.draw(0, start, style.copyWith(color: e.dim));
    } else {
      builder.hidden(0, start);
    }
  }
  final under = <Widget>[];
  if (_hasInline(b.kind)) {
    final nodes = parseInline(text, start, end, b.kind != BlockKind.heading, refs);
    InlineDisplay(
      builder,
      e,
      active: active,
      embed: embed,
      under: active ? under : null,
      footnote: footnotes == null ? null : (mark) => footnotes.of(b, mark, block.fieldStart),
      scaler: scaler,
      missing: missing,
      hovered: hovered,
    ).draw(nodes, style);
  }
  // A heading's closing `#`s (`## Title ##`) are markers too.
  if (end < text.length) {
    active ? builder.draw(end, text.length, style.copyWith(color: e.dim)) : builder.hidden(end, text.length);
  }
  final d = builder.build();
  return under.isEmpty
      ? d
      : BlockDisplay(d.span, d.toField, d.toDisplay, links: d.links, marks: d.marks, under: under);
}

/// A line of a link reference definition away from the caret (internal 1137, 1146): dimmed,
/// metadata rather than text (CommonMark draws nothing), the destination ([url]: where in
/// [text]) in the links' colour and opened by a tap. A definition's other lines (a title or
/// label going on) are dimmed.
BlockDisplay _definition(String text, TextStyle style, EditorStyles e, ({SourceRange at, String url})? url) {
  final dim = style.copyWith(color: e.dim);
  final builder = DisplayBuilder(text, style);
  if (url == null) return (builder..draw(0, text.length, dim)).build();
  final r = url.at;
  return (builder
        ..draw(0, r.start, dim)
        ..link(r.start, r.end, UrlLinkTarget(unescapeMarkdown(url.url)))
        ..draw(r.start, r.end, style.copyWith(color: e.link))
        ..draw(r.end, text.length, dim))
      .build();
}

bool _hasInline(BlockKind kind) => switch (kind) {
  BlockKind.paragraph ||
  BlockKind.heading ||
  BlockKind.bullet ||
  BlockKind.ordered ||
  BlockKind.task ||
  BlockKind.quote ||
  BlockKind.calloutHeader ||
  BlockKind.footnote => true,
  _ => false,
};

/// The part of `[from, to]` (note offsets) inside [b], in field offsets; null when none of it
/// is (a collapsed range only inside the block's caret-able range).
FieldRange? fieldRangeIn(EditorBlock b, int from, int to) {
  if (to < b.contentStart || from > b.end || (from == to && (from < b.contentStart || from > b.contentEnd))) {
    return null;
  }
  if (from >= b.end && from != to) return null;
  final length = b.fieldText.length;
  final a = (from - b.contentStart).clamp(0, length);
  final z = (to - b.contentStart).clamp(0, length);
  return FieldRange(a, z, pastEnd: to > b.contentEnd);
}

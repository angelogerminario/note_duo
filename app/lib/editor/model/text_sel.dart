import 'dart:math';

import 'package:obsidian_md/obsidian_md.dart';

/// A selection in note offsets (UTF-16): where it started ([anchor]) and where it moves
/// ([head]). Collapsed, it is the caret.
final class TextSel {
  const TextSel(this.anchor, this.head);
  const TextSel.collapsed(int offset) : anchor = offset, head = offset;

  /// [range] with its start as the anchor.
  TextSel.of(SourceRange range) : anchor = range.start, head = range.end;

  final int anchor, head;

  int get start => min(anchor, head);
  int get end => max(anchor, head);
  bool get isCollapsed => anchor == head;
  SourceRange get range => SourceRange(start, end);

  /// Both ends moved by [f].
  TextSel map(int Function(int offset) f) => TextSel(f(anchor), f(head));

  @override
  bool operator ==(Object other) => other is TextSel && other.anchor == anchor && other.head == head;

  @override
  int get hashCode => Object.hash(anchor, head);

  @override
  String toString() => 'TextSel($anchor, $head)';
}

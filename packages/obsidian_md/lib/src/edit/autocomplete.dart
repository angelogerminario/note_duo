import '../source_range.dart';
import 'edit_result.dart';
import 'edit_source.dart';
import 'line_prefix.dart';

enum AutocompleteKind { link, embed, tag, slash }

/// An autocomplete trigger at the caret: `[[link`, `![[embed`, `#tag`, `/slash`.
final class AutocompleteContext {
  const AutocompleteContext(this.kind, this.query, this.queryRange, this.triggerRange);

  final AutocompleteKind kind;

  /// What was typed after the trigger.
  final String query;
  final SourceRange queryRange;

  /// Trigger and query (`[[que`, `#ta`, `/hea`): anchor the popover at its start.
  final SourceRange triggerRange;

  @override
  bool operator ==(Object other) =>
      other is AutocompleteContext &&
      other.kind == kind &&
      other.query == query &&
      other.queryRange == queryRange &&
      other.triggerRange == triggerRange;

  @override
  int get hashCode => Object.hash(kind, query, queryRange, triggerRange);

  @override
  String toString() => 'AutocompleteContext(${kind.name}, "$query", $queryRange)';
}

/// Letters, digits, `_ - /` and anything beyond ASCII.
bool _queryChar(int c, {required bool slash}) =>
    (c >= 0x30 && c <= 0x39) ||
    (c >= 0x41 && c <= 0x5A) ||
    (c >= 0x61 && c <= 0x7A) ||
    c == 0x5F ||
    c == 0x2D ||
    (slash && c == 0x2F) ||
    c >= 0x80;

/// The autocomplete context at [caret], if any: call after every edit and selection change;
/// null dismisses the popover.
AutocompleteContext? autocompleteAt(EditSource src, int caret) {
  final c = caret.clamp(0, src.length);
  if (src.inLiteral(c)) return null;
  final l = src.line(c);
  final base = src.lineRange(l).start;
  final u = src.text.substring(base, c).codeUnits;

  // [[link / ![[embed: the nearest `[[` not closed by `]]` before the caret.
  for (var i = u.length - 1; i >= 1; i--) {
    if (u[i] == 0x5D && u[i - 1] == 0x5D) break;
    if (u[i] == 0x5B && u[i - 1] == 0x5B) {
      final q = u.sublist(i + 1);
      if (q.contains(0x7C) || q.contains(0x5B) || q.contains(0x5D)) return null; // | [ ]
      final open = i - 1;
      final embed = open > 0 && u[open - 1] == 0x21;
      final start = embed ? open - 1 : open;
      return AutocompleteContext(
        embed ? AutocompleteKind.embed : AutocompleteKind.link,
        String.fromCharCodes(q),
        SourceRange(base + i + 1, base + u.length),
        SourceRange(base + start, base + u.length),
      );
    }
  }

  final prefixLength = LinePrefix.parse(src.lineText(l)).length;
  bool boundary(int s) => s < 2 || const [0x20, 0x09, 0x3E, 0x28].contains(u[s - 2]);

  AutocompleteContext context(AutocompleteKind kind, int s) => AutocompleteContext(
    kind,
    String.fromCharCodes(u.sublist(s)),
    SourceRange(base + s, base + u.length),
    SourceRange(base + s - 1, base + u.length),
  );

  // /slash: the query has no slashes.
  var s = u.length;
  while (s > 0 && _queryChar(u[s - 1], slash: false)) {
    s--;
  }
  if (s > 0 && u[s - 1] == 0x2F && boundary(s) && u.length - s <= 30) {
    return context(AutocompleteKind.slash, s);
  }

  // #tag: nested tags have slashes.
  s = u.length;
  while (s > 0 && _queryChar(u[s - 1], slash: true)) {
    s--;
  }
  if (s > 0 && u[s - 1] == 0x23 && boundary(s)) {
    final q = u.sublist(s);
    // A `#` at the line start with nothing after it is probably a heading being typed.
    if (q.isEmpty && s - 1 <= prefixLength) return null;
    if (q.isNotEmpty && q.every((c) => c >= 0x30 && c <= 0x39)) return null;
    return context(AutocompleteKind.tag, s);
  }
  return null;
}

EditResult? applySuggestion(AutocompleteContext ctx, String insert, bool keepOpen, EditSource src) {
  final qr = ctx.queryRange;
  if (qr.end > src.length) return null;
  switch (ctx.kind) {
    case AutocompleteKind.link || AutocompleteKind.embed:
      final closed = src.text.startsWith(']]', qr.end);
      final caret = qr.start + insert.length + (keepOpen ? 0 : 2);
      return EditResult.replacing(qr, closed ? insert : '$insert]]', SourceRange.at(caret));
    case AutocompleteKind.tag:
      final next = src.charAt(qr.end);
      final needsSpace = next == null || !' \t\n\r'.contains(next);
      return EditResult.replacing(
        qr,
        needsSpace ? '$insert ' : insert,
        SourceRange.at(qr.start + insert.length + 1),
      );
    case AutocompleteKind.slash:
      return null;
  }
}

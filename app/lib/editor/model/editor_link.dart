import 'package:obsidian_md/obsidian_md.dart';

/// Where a link in a note goes.
sealed class LinkTarget {
  const LinkTarget();
}

/// `[[target#heading|alias]]` or `![[embed]]`.
final class WikiLinkTarget extends LinkTarget {
  const WikiLinkTarget(this.target);
  final WikiTarget target;

  @override
  bool operator ==(Object other) => other is WikiLinkTarget && other.target == target;
  @override
  int get hashCode => target.hashCode;
}

/// `[text](https://…)`, `<https://…>` or a bare URL.
final class UrlLinkTarget extends LinkTarget {
  const UrlLinkTarget(this.url);
  final String url;

  @override
  bool operator ==(Object other) => other is UrlLinkTarget && other.url == url;
  @override
  int get hashCode => url.hashCode;
}

/// `#tag` (the name without `#`).
final class TagLinkTarget extends LinkTarget {
  const TagLinkTarget(this.tag);
  final String tag;

  @override
  bool operator ==(Object other) => other is TagLinkTarget && other.tag == tag;
  @override
  int get hashCode => tag.hashCode;
}

/// A footnote's mark (`[^1]`, `^[text]`): a tap shows its text.
final class FootnoteLinkTarget extends LinkTarget {
  const FootnoteLinkTarget(this.footnote);
  final Footnote footnote;

  @override
  bool operator ==(Object other) =>
      other is FootnoteLinkTarget &&
      other.footnote.number == footnote.number &&
      other.footnote.text == footnote.text;
  @override
  int get hashCode => Object.hash(footnote.number, footnote.text);
}

/// A link drawn in a block: the source range `[from, to)` (field offsets in a display, note
/// offsets once hit) and its target.
final class EditorLink {
  const EditorLink(this.from, this.to, this.target);

  final int from, to;
  final LinkTarget target;

  EditorLink shifted(int by) => EditorLink(from + by, to + by, target);

  bool contains(int offset) => offset >= from && offset < to;

  /// The caret at [offset] touches the link: it is being edited (it behaves
  /// like text).
  bool touches(int offset) => offset >= from && offset <= to;

  @override
  String toString() => 'EditorLink($from, $to, $target)';
}

/// The target of an inline node a tap opens, or null (an autolink's URL as `autolinkHref` makes
/// it: `mailto:` for an email address, `http://` before `www.`). A link's
/// destination opens with its backslash escapes resolved (`/a\*` opens `/a*`); an autolink has
/// none.
LinkTarget? linkTargetOf(InlineNode node) => switch (node.kind) {
  InlineKind.wikiLink || InlineKind.embed when node.target != null => WikiLinkTarget(node.target!),
  InlineKind.autolink when node.url != null => UrlLinkTarget(autolinkHref(node.url!)),
  InlineKind.link || InlineKind.image when node.url != null => UrlLinkTarget(unescapeMarkdown(node.url!)),
  InlineKind.tag when node.name != null => TagLinkTarget(node.name!),
  _ => null,
};

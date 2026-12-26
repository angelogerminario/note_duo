import '../source_range.dart';

/// Kinds of inline syntax inside one line (or one table cell).
enum InlineKind {
  text,
  emphasis,
  strong,
  strikethrough,

  /// `==text==`.
  highlight,
  code,

  /// `$x$` or `$$x$$` inside a line.
  math,

  /// `[text](url "title")`: [InlineNode.url], [InlineNode.title].
  link,

  /// `![alt](src)`: [InlineNode.url], [InlineNode.title].
  image,

  /// `[[target#heading|alias]]`: [InlineNode.target].
  wikiLink,

  /// `![[target|size]]`: [InlineNode.target].
  embed,

  /// `#tag`: [InlineNode.name] without the `#`.
  tag,

  /// `[^label]` ([InlineNode.name] = label) or inline `^[text]` (name null, children).
  footnoteRef,

  /// `%% hidden %%`.
  comment,

  /// A tag from the safe HTML subset: [InlineNode.name] is `kbd` or `/kbd`.
  html,

  /// `<https://…>`, `<me@x.org>` or a bare `https://…`: [InlineNode.url].
  autolink,

  /// A trailing ` ^block-id` (or a line that is only `^id`): [InlineNode.name].
  blockId,

  /// A character reference (`&amp;`, `&#169;`, `&#xA9;`): [InlineNode.name] is the text it
  /// stands for.
  entity,
}

/// One inline construct with exact UTF-16 ranges in the note's text.
///
/// [markers] are the syntax characters live preview hides when the caret is elsewhere (`**`,
/// `[[`, `](url)`), sorted and inside [range]. Text is read back from the source through the
/// ranges, so nodes never copy large strings.
final class InlineNode {
  const InlineNode(
    this.kind,
    this.range, {
    this.content,
    this.markers = const [],
    this.children = const [],
    this.target,
    this.url,
    this.title,
    this.name,
  });

  final InlineKind kind;

  /// The whole construct, markers included.
  final SourceRange range;

  /// The inner text (between `**` and `**`); null when not meaningful.
  final SourceRange? content;
  final List<SourceRange> markers;
  final List<InlineNode> children;

  /// Wikilinks and embeds.
  final WikiTarget? target;

  /// Link destination, image source or autolink URL, as written (escapes kept: the source
  /// ranges of a rename rely on it; `unescapeMarkdown` gives what it opens).
  final String? url;

  /// Link or image title, its backslash escapes resolved.
  final String? title;

  /// Tag name, footnote label, HTML tag or block id; a reference link's label as written (its
  /// [url] and [title] are its definition's); the text an entity stands for.
  final String? name;

  /// This node and every descendant, depth first.
  Iterable<InlineNode> get walk sync* {
    yield this;
    for (final c in children) {
      yield* c.walk;
    }
  }

  @override
  String toString() => '${kind.name}$range${children.isEmpty ? '' : children}';
}

/// The parts of `[[target#heading#^block|alias]]` / `![[image.png|300]]`.
final class WikiTarget {
  const WikiTarget(this.target, {this.heading, this.blockId, this.alias});

  /// Note name or path as written (`Projects/Duo`, `photo.png`); empty for `[[#Heading]]`.
  final String target;

  /// The `#Heading` part without `#` (nested headings stay joined with `#`).
  final String? heading;

  /// The `#^id` part without `#^`.
  final String? blockId;

  /// Text after `|`; for image embeds the size (`300`, `300x200`).
  final String? alias;

  @override
  bool operator ==(Object other) =>
      other is WikiTarget &&
      other.target == target &&
      other.heading == heading &&
      other.blockId == blockId &&
      other.alias == alias;

  @override
  int get hashCode => Object.hash(target, heading, blockId, alias);

  @override
  String toString() =>
      'WikiTarget($target'
      '${heading == null ? '' : ' #$heading'}'
      '${blockId == null ? '' : ' ^$blockId'}'
      '${alias == null ? '' : ' |$alias'})';
}

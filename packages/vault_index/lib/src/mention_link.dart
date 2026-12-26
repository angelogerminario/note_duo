import 'package:obsidian_md/obsidian_md.dart' show SourceRange, extractMetadata, plainRangeInSource;

import 'index_types.dart';
import 'text_utils.dart';

/// Where [mention] is in [text], the mentioning note as it is now: null when the note changed
/// around it since the index read it, or when its words aren't plain text there (inside a
/// link, code, across `**`: Obsidian's "Link" on an unlinked mention).
SourceRange? mentionInSource(String text, UnlinkedMention mention) {
  final plain = extractMetadata(text).plainText;
  final r = mention.range;
  if (r.end > plain.length || TextSnippets.context(plain, r.start, r.end) != mention.context) return null;
  return plainRangeInSource(text, r);
}

/// The wikilink that replaces a mention's [words] with a link to the note at [linkText] (its
/// shortest link): `[[linkText]]`, or `[[linkText|words]]` when the words read otherwise (an
/// alias, another case), so the note reads the same.
String mentionLink(String linkText, String words) =>
    words == linkText ? '[[$linkText]]' : '[[$linkText|$words]]';

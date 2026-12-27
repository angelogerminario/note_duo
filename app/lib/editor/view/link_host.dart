import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:vault/vault.dart' show ImportResult, OutsideFile, VaultPath;
import 'package:vault_index/vault_index.dart' show TagCount;


import '../model/editor_link.dart';

/// Where a link's preview points: a note's title and text, or a line for a URL or a tag.
class LinkPreview {
  const LinkPreview(this.title, {this.text, this.missing = false});

  final String title;

  /// The linked note's Markdown; null for anything but a note.
  final String? text;

  /// A wikilink to a note that doesn't exist yet (opening it creates it).
  final bool missing;
}

/// Where a link opens: [tap] as a plain tap does (in place; on the unfolded Duo, on the other
/// half), [here] in place, [newTab], or [beside] on the page's other side.
enum LinkPlace { tap, here, newTab, beside }

/// What the editor asks of the app for links: opening goes through the workspace (features never
/// import features), resolution through the index.
abstract interface class LinkHost {
  /// Opens [target]: a note or file (created when a wikilink's note is missing, as Obsidian
  /// does), a URL in the browser, a tag's page. [link]: where the link is on the
  /// screen, for the line to what opens beside it.
  Future<void> open(LinkTarget target, {LinkPlace place = LinkPlace.here, Rect? Function()? link});

  /// Whether the page has room for two sides ([LinkPlace.beside]).
  bool get hasRoomBeside;

  Future<LinkPreview> preview(LinkTarget target);

  /// Those of [targets] (wikilinks' targets as written) no note or file answers to: asked for a
  /// whole note at once.
  Future<Set<String>> missing(Set<String> targets);

  /// An event when notes or files came, went or changed ([missing] may answer otherwise).
  Stream<void> get changes;

  /// What an embed (`![[…]]`, `![](…)`) at [target] shows.
  Future<EmbedContent> embed(LinkTarget target);

  /// The pasteboard holds images or files and no text, and the vault can be written.
  Future<bool> canPasteFiles();

  /// Saves the pasteboard's images and files in the attachment folder: each one's link text,
  /// what goes between `![[` and `]]`; empty when there are none to save.
  Future<List<String>> pasteFiles();

  /// Saves [files] dropped from another app where pasted ones go; which were, and which not.
  Future<ImportResult> attach(List<OutsideFile> files);

  /// Images the user picks (the photo library, an open panel), saved like pasted ones: their
  /// link texts; empty when cancelled or the vault can't be written.
  Future<List<String>> pickImages();

  /// Whether a photo can be taken here ([takePhoto]): a device with a camera.
  bool get hasCamera;

  /// A photo taken with the camera, saved like a pasted image: its link text; empty when
  /// cancelled or the vault can't be written.
  Future<List<String>> takePhoto();

  /// A new, empty canvas in the new-note folder; null when it can't be made.
  Future<VaultPath?> newCanvas();

  /// The vault's canvases for [query] (the quick switcher's ranking), each with its link text.
  Future<List<LinkSuggestion>> suggestCanvases(String query);

  /// Opens [path] in the note's tab: a file just made, before the index has it.
  Future<void> openPath(VaultPath path);

  /// The link text of a vault file dropped into the note: its name when that finds it
  /// (Obsidian's shortest form; a note's without `.md`), else its path.
  Future<String> linkTextOf(VaultPath path);

  /// Notes for `[[query` (the quick switcher's ranking), each with its link text.
  Future<List<LinkSuggestion>> suggestLinks(String query);

  /// The vault's tags for `#query` ([rankTags]).
  Future<List<LinkSuggestion>> suggestTags(String query);
}

/// A row of the `[[` or `#` suggestions: what it shows, and what goes in for the query.
final class LinkSuggestion {
  const LinkSuggestion(this.title, this.insert, {this.detail});

  final String title;
  final String insert;

  /// A note's folder, a tag's count.
  final String? detail;
}

/// The tags containing [query] (any case): those starting with it first, then the most used, at
/// most [limit].
List<TagCount> rankTags(List<TagCount> tags, String query, {int limit = 12}) {
  final q = query.toLowerCase();
  bool starts(TagCount t) => t.tag.toLowerCase().startsWith(q);
  final hits =
      [
        for (final t in tags)
          if (t.tag.toLowerCase().contains(q)) t,
      ]..sort((a, b) {
        if (starts(a) != starts(b)) return starts(a) ? -1 : 1;
        if (a.count != b.count) return b.count - a.count;
        return a.tag.compareTo(b.tag);
      });
  return hits.take(limit).toList();
}

/// What an embed shows (internal EDITOR §6, internal PARITY M16).
sealed class EmbedContent {
  const EmbedContent(this.name);

  /// The file's name as shown: a note's title, an image's file name, a missing link's target.
  final String name;
}

/// A note, or its part under a heading or a block (`![[Note#Heading]]`, `![[Note#^id]]`).
final class NoteEmbed extends EmbedContent {
  const NoteEmbed(super.name, this.text);

  /// The Markdown embedded.
  final String text;
}

/// An image from the vault ([bytes]) or the web ([url]).
final class ImageEmbed extends EmbedContent {
  const ImageEmbed(super.name, {this.bytes, this.url});

  final Uint8List? bytes;
  final String? url;
}

enum FileEmbedKind { pdf, canvas, audio, video, other }

/// Any other file (a PDF, a canvas): a card that opens it, with what `FileEmbedBodies` shows
/// of it (a canvas: its board).
final class FileEmbed extends EmbedContent {
  const FileEmbed(super.name, this.kind, {this.path});

  final FileEmbedKind kind;
  final VaultPath? path;
}

/// A link to nothing: no such file, heading or block.
final class MissingEmbed extends EmbedContent {
  const MissingEmbed(super.name);
}

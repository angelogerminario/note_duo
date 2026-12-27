// How Note Duo merges file contents when two devices changed the same file:
// - notes and other text: word-level three-way merge; created on both devices: union;
// - .canvas: card by card, key by key (card text merged as text), ink stroke by stroke;
// - app settings (.noteduo/, .obsidian/): ours wins quietly, but the flashcards' records
//   (.noteduo/flashcards.json) merge card by card, the one answered last winning;
// - the app's writing guide: the newer version, or the one somebody changed;
// - anything else (images, PDFs, old-format ink .svg): ours stays, theirs becomes a
//   conflict copy.
import 'dart:convert';
import 'dart:typed_data';

import 'package:json_canvas/json_canvas.dart';
import 'package:study/study.dart' show StudyRecords;
import 'package:vault/vault.dart' show WritingGuide, prettyJson;

import '../git/git_types.dart';
import '../merge/text_merge.dart';

final class VaultContentMerger implements GitContentMerger {
  const VaultContentMerger();

  static const textExtensions = {
    'md', 'markdown', 'txt', 'csv', 'tsv', 'html', 'css', 'js', 'yaml', 'yml', 'base', 'tex', 'org', //
  };

  @override
  ContentMergeResult merge(String path, Uint8List? base, Uint8List ours, Uint8List theirs) {
    if (path == studyRecordsPath) return ContentMerged(_studyRecords(ours, theirs));
    final first = path.split('/').first;
    if (first == '.noteduo' || first == '.obsidian') return ContentMerged(ours);
    if (path == WritingGuide.path.value) {
      if (WritingGuide.pick(ours, theirs) case final guide?) return ContentMerged(guide);
    }
    final ext = _extension(path);
    if (ext == 'canvas' || textExtensions.contains(ext) || (ext.isEmpty && isText(ours) && isText(theirs))) {
      final o = _utf8(ours), t = _utf8(theirs);
      if (o != null && t != null) {
        final merged = mergeText(path, base == null ? null : _utf8(base), o, t);
        if (merged != null) {
          final data = Uint8List.fromList(utf8.encode(merged.text));
          return merged.isClean ? ContentMerged(data) : ContentConflict(data);
        }
      }
    }
    return ContentConflict(ours);
  }

  /// Merges text the way files merge: a canvas card by card, anything else word by word
  /// (a union when there is no [base]). Also for documents open in the app, merged in memory
  /// with what was typed since the last save. Null when a `.canvas` side isn't a canvas.
  static ({String text, bool isClean})? mergeText(String path, String? base, String ours, String theirs) {
    if (_extension(path) == 'canvas') {
      final result = CanvasMerge.merge(base: base, ours: ours, theirs: theirs, text: _cardText);
      return result == null ? null : (text: result.text, isClean: !result.hasConflicts);
    }
    if (base == null) return (text: TextMerge.union(ours, theirs), isClean: true);
    final result = TextMerge.merge(base: base, ours: ours, theirs: theirs);
    return (text: result.text, isClean: result.isClean);
  }

  /// Card text edited on both sides: merged word by word; overlapping edits keep ours and
  /// count as a conflict (theirs goes to the conflict copy).
  static String? _cardText(String base, String ours, String theirs) {
    final result = TextMerge.merge(base: base, ours: ours, theirs: theirs);
    return result.isClean ? result.text : null;
  }

  /// The flashcards' records (FILE_FORMATS.md).
  static const studyRecordsPath = '.noteduo/${StudyRecords.fileName}.json';

  /// Both sides' records, card by card ([StudyRecords.merge]); a side that isn't JSON counts as none.
  static Uint8List _studyRecords(Uint8List ours, Uint8List theirs) {
    StudyRecords read(Uint8List data) {
      try {
        return StudyRecords.fromJson(jsonDecode(_utf8(data) ?? ''));
      } on FormatException {
        return const StudyRecords();
      }
    }

    final merged = StudyRecords.merge(read(ours), read(theirs));
    return Uint8List.fromList(utf8.encode(prettyJson(merged.toJson())));
  }

  /// No NUL in the first 8,000 bytes and valid UTF-8.
  static bool isText(Uint8List data) {
    final head = data.length > 8000 ? Uint8List.sublistView(data, 0, 8000) : data;
    return !head.contains(0) && _utf8(data) != null;
  }

  static String? _utf8(Uint8List data) {
    try {
      return utf8.decode(data);
    } on FormatException {
      return null;
    }
  }

  static String _extension(String path) {
    final name = path.substring(path.lastIndexOf('/') + 1);
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? '' : name.substring(dot + 1).toLowerCase();
  }
}

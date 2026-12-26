import 'package:vault_index/vault_index.dart';

/// A text hit's line: the text around the match, less the note's title when it starts with it
/// (its first heading; the title is on the line above), the matches moved along.
(String, List<(int, int)>) snippetOf(SearchHit hit) {
  final text = hit.snippet, matches = [for (final r in hit.matchRanges) (r.start, r.end)];
  if (hit.title.isEmpty || !text.startsWith(hit.title)) return (text, matches);
  var cut = hit.title.length;
  while (cut < text.length && (text[cut] == ' ' || text[cut] == '\n')) {
    cut++;
  }
  if (cut >= text.length) return (text, matches);
  return (
    text.substring(cut),
    [
      for (final (a, b) in matches)
        if (a >= cut) (a - cut, b - cut),
    ],
  );
}

import 'package:flutter/services.dart' show TextEditingValue, TextRange;

/// What a keyboard that sends its whole text each time (Linux's: `ImeBridge`) changed from [old] to
/// [next]: the range of [old] replaced and what took its place. Typing replaces what was being
/// composed, else what was selected, so those come first: `**|**` with a `*` typed, or a word typed
/// over itself, looks the same wherever the change was. Anything else (an input method deleting
/// around the caret) is what differs, the end of it at the new caret where the text allows it.
({TextRange range, String text}) wholeTextChange(TextEditingValue old, TextEditingValue next) {
  final a = old.text, b = next.text;
  for (final range in [old.composing, old.selection]) {
    if (!range.isValid || range.end > a.length) continue;
    final after = a.length - range.end;
    if (b.length >= range.start + after &&
        b.startsWith(a.substring(0, range.start)) &&
        b.endsWith(a.substring(range.end))) {
      return (range: range, text: b.substring(range.start, b.length - after));
    }
  }
  final caret = next.selection.isValid ? next.selection.end : 0;
  var endA = a.length, endB = b.length;
  while (endA > 0 && endB > caret && a.codeUnitAt(endA - 1) == b.codeUnitAt(endB - 1)) {
    endA--;
    endB--;
  }
  var start = 0;
  while (start < endA && start < endB && a.codeUnitAt(start) == b.codeUnitAt(start)) {
    start++;
  }
  return (range: TextRange(start: start, end: endA), text: b.substring(start, endB));
}

import 'package:obsidian_md/obsidian_md.dart';

/// The tests' notation: `‸` = caret, `«…»` = selection.
(String, SourceRange) parseMarked(String marked) {
  final caret = marked.indexOf('‸');
  if (caret >= 0) return (marked.replaceFirst('‸', ''), SourceRange.at(caret));
  final open = marked.indexOf('«'), close = marked.indexOf('»');
  if (open >= 0 && close >= 0) {
    return (marked.replaceFirst('»', '').replaceFirst('«', ''), SourceRange(open, close - 1));
  }
  return (marked, SourceRange.at(marked.length));
}

String renderMarked(String text, SourceRange sel) => sel.isEmpty
    ? text.replaceRange(sel.start, sel.start, '‸')
    : text.replaceRange(sel.end, sel.end, '»').replaceRange(sel.start, sel.start, '«');

const engine = EditEngine();

/// Runs [command] on marked text; the marked result, or null when it doesn't apply.
String? run(EditCommand command, String marked, {EditEngine with_ = engine}) {
  final (text, sel) = parseMarked(marked);
  final r = with_.apply(command, text, sel);
  return r == null ? null : renderMarked(r.applyTo(text), r.selection);
}

EditResult? result(EditCommand command, String marked) {
  final (text, sel) = parseMarked(marked);
  return engine.apply(command, text, sel);
}

AutocompleteContext? context(String marked) {
  final (text, sel) = parseMarked(marked);
  return engine.autocomplete(text, sel.start);
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:re_highlight/languages/all.dart';
import 'package:re_highlight/re_highlight.dart';

/// A highlighted run of code: `[from, to)` in the code, and its highlight.js scope
/// (`keyword`, `title.function_`, …).
typedef CodeRun = ({int from, int to, String scope});

/// Syntax highlighting for code blocks (internal EDITOR §6) with highlight.js's grammars
/// (`re_highlight`, 197 languages): the runs of a code's text that have a scope, as ranges, so
/// the editor draws them over the source and keeps its offsets. One per editor; results cached.
class CodeHighlighter {
  CodeHighlighter() {
    _highlight.registerLanguages(builtinAllLanguages);
  }

  final _highlight = Highlight();
  final _cache = <(String, String), List<CodeRun>>{};

  /// Entries kept: the code blocks of a few notes.
  static const _cacheSize = 256;

  /// Coloring runs while the page is drawn: a file pasted whole, or a line of thousands of characters
  /// (minified code), would hold it up for seconds.
  static bool _isTooMuch(String code) {
    if (code.length > 100000) return true;
    for (var from = 0; from < code.length;) {
      final end = code.indexOf('\n', from);
      if ((end < 0 ? code.length : end) - from > 5000) return true;
      if (end < 0) break;
      from = end + 1;
    }
    return false;
  }

  /// The runs of [code] in [language] (a fence's info word, case ignored); null when the
  /// language is missing or unknown.
  List<CodeRun>? runs(String code, String? language) {
    final name = language?.toLowerCase();
    if (name == null || name.isEmpty || _highlight.getLanguage(name) == null) return null;
    if (_isTooMuch(code)) return const [];
    final key = (name, code);
    if (_cache[key] case final runs?) return runs;
    if (_cache.length >= _cacheSize) _cache.remove(_cache.keys.first);
    final collector = _RunCollector();
    _highlight.highlight(code: code, language: name).render(collector);
    return _cache[key] = collector.runs;
  }
}

/// The one the notes' miniatures share: a page of them would each learn all the languages.
final codeHighlighterProvider = Provider((ref) => CodeHighlighter());

/// Records each text with the innermost scope around it.
class _RunCollector implements HighlightRenderer {
  final runs = <CodeRun>[];
  final _scopes = <String?>[];
  var _at = 0;

  @override
  void addText(String text) {
    final scope = _scopes.lastWhere((s) => s != null, orElse: () => null);
    if (scope != null && text.isNotEmpty) runs.add((from: _at, to: _at + text.length, scope: scope));
    _at += text.length;
  }

  @override
  void openNode(DataNode node) => _scopes.add(node.scope);

  @override
  void closeNode(DataNode node) => _scopes.removeLast();
}

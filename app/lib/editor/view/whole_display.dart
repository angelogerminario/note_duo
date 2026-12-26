import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../renderers/code_highlighter.dart';
import '../model/editor_doc.dart';
import 'block_display.dart';
import 'display_builder.dart';
import 'editor_styles.dart';

/// What a whole block draws away from the caret (internal EDITOR §6): code and properties without their
/// fences, highlighted, a comment's words on one line, code without the indent that isn't its own (`SourceBlock.codeLines`; math
/// is a widget: `MathView`). Hidden text stays in the display map, so a tap lands on the character
/// under it. Null: its source as it is.
BlockDisplay? wholeDisplay(EditorBlock block, TextStyle style, EditorStyles e, CodeHighlighter? code) {
  final b = block.block;
  return switch (b.kind) {
    BlockKind.code => _lines(block, style, e, code, b.language, b.codeLines()),
    BlockKind.comment when isWholeComment(b) => _comment(block, e),
    BlockKind.frontmatter => _lines(block, style, e, code, 'yaml', _between(b.innerLines())),
    _ => null,
  };
}

/// A block that is a comment and nothing else (`%% a %% b` is one block, its `b` is text): it shows
/// as one quiet line.
bool isWholeComment(SourceBlock b) {
  if (b.kind != BlockKind.comment) return false;
  final text = b.source.trim();
  return text.indexOf('%%', 2) == text.length - 2;
}

/// A comment's words on one line, small and dimmed, its `%%`s hidden and its lines joined: the
/// character under a tap is still the source's.
BlockDisplay _comment(EditorBlock block, EditorStyles e) {
  final text = block.fieldText, style = e.comment;
  final builder = DisplayBuilder(text, style);
  final open = text.indexOf('%%') + 2, close = text.lastIndexOf('%%');
  final body = RegExp(r'\S(?:[^\n]*\S)?').allMatches(text.substring(open, close < open ? open : close));
  if (body.isEmpty) return (builder..shown(0, text.length, 'Empty comment', style)).build();
  var at = 0;
  for (final line in body) {
    final from = open + line.start;
    at == 0 ? builder.hidden(0, from) : builder.shown(at, from, ' ', style);
    at = open + line.end;
    builder.draw(from, at, style);
  }
  return (builder..hidden(at, text.length)).build();
}

/// The lines between a block's first and last.
List<SourceRange> _between(List<SourceRange> lines) =>
    lines.length < 2 ? const [] : lines.sublist(1, lines.length - 1);

/// The small label over a whole block away from the caret: its language, Properties.
String? wholeLabel(SourceBlock b) => switch (b.kind) {
  BlockKind.code when b.isFenced && b.closed => b.language,
  BlockKind.frontmatter => 'Properties',
  _ => null,
};

/// [body] (ranges of the block's source), highlighted in [language]; everything else (fences,
/// quote markers, indent) hidden. Null when [body] is empty.
BlockDisplay? _lines(
  EditorBlock block,
  TextStyle style,
  EditorStyles e,
  CodeHighlighter? code,
  String? language,
  List<SourceRange> body,
) {
  final b = block.block;
  final f = block.fieldStart;
  final text = block.fieldText;
  if (body.isEmpty) return null;
  final runs = code?.runs([for (final r in body) r.of(b.source)].join('\n'), language) ?? const <CodeRun>[];
  final builder = DisplayBuilder(text, style);
  var joined = 0, next = 0;
  for (final (k, line) in body.indexed) {
    final from = line.start - f, to = line.end - f;
    if (k == 0) {
      builder.hidden(0, from);
    } else {
      final end = body[k - 1].end - f;
      final nl = text.indexOf('\n', end);
      builder
        ..hidden(end, nl)
        ..draw(nl, nl + 1, style)
        ..hidden(nl + 1, from);
    }
    final length = to - from;
    for (; next < runs.length && runs[next].from < joined + length; next++) {
      final run = runs[next];
      final a = math.max(run.from, joined) - joined, z = math.min(run.to, joined + length) - joined;
      if (codeStyle(run.scope, style, e) case final s? when z > a) builder.draw(from + a, from + z, s);
      if (run.to > joined + length) break; // it goes on on the next line
    }
    joined += length + 1;
  }
  builder.hidden(body.last.end - f, text.length);
  return builder.build();
}

/// The look of a highlight.js scope (the theme's five colours of code); null: plain.
TextStyle? codeStyle(String scope, TextStyle base, EditorStyles e) {
  final n = e.named;
  final color = switch (scope.split('.').first) {
    'keyword' || 'doctag' || 'selector-tag' || 'template-tag' => n.code('keyword'),
    'string' || 'regexp' || 'addition' || 'char' => n.code('string'),
    'number' || 'literal' || 'symbol' || 'bullet' || 'link' => n.code('number'),
    'title' || 'section' || 'selector-id' || 'selector-class' => n.code('function'),
    'built_in' || 'type' || 'class' || 'name' || 'tag' => n.code('type'),
    'attr' || 'attribute' || 'property' || 'variable' || 'template-variable' || 'selector-attr' => n.code('type'),
    'meta' => e.dim,
    'deletion' => n.red,
    'comment' || 'quote' => e.dim,
    _ => null,
  };
  if (color == null) return null;
  return base.copyWith(color: color, fontStyle: scope == 'comment' ? FontStyle.italic : null);
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obsidian_md/obsidian_md.dart' show BlockKind, headingPlainText;

import '../../editor/model/editor_doc.dart';
import '../../services/services.dart';

/// One heading of the outline: its level (1–6), plain text and where its line starts.
typedef OutlineHeading = ({int level, String text, int offset});

/// [doc]'s headings, in order. A walk over its blocks: only headings are parsed.
List<OutlineHeading> outlineOf(EditorDoc doc) => [
  for (final b in doc.blocks)
    if (b.kind == BlockKind.heading)
      (
        level: b.block.headingLevel,
        text: headingPlainText(b.block.source, b.block.prefixLength, b.block.contentEnd),
        offset: b.start,
      ),
];

/// What the outline shows of [headings] at [depth] levels (counted from the note's top
/// level), and the index among them of the one [caret] is under.
({List<OutlineHeading> shown, int levels, int top, int? current}) outlineView(
  List<OutlineHeading> headings, {
  required int depth,
  required int caret,
}) {
  if (headings.isEmpty) return (shown: const [], levels: 0, top: 1, current: null);
  var top = 6, bottom = 1;
  for (final h in headings) {
    if (h.level < top) top = h.level;
    if (h.level > bottom) bottom = h.level;
  }
  final shown = [
    for (final h in headings)
      if (h.level - top < depth) h,
  ];
  final current = shown.lastIndexWhere((h) => h.offset <= caret);
  return (shown: shown, levels: bottom - top + 1, top: top, current: current < 0 ? null : current);
}

/// How many levels the outline lists, on this device; null: all.
const outlineDepthPreference = Preference<int?>('outline.depth', Saved.number);

/// How many levels the outline lists (6: all), [outlineDepthPreference] changed at once.
final outlineDepthProvider = NotifierProvider<OutlineDepth, int>(OutlineDepth.new);

class OutlineDepth extends Notifier<int> {
  static const all = 6;

  @override
  int build() => ref.watch(outlineDepthPreference.provider) ?? all;

  void choose(int depth) {
    state = depth;
    ref.read(devicePreferencesProvider.notifier).set(outlineDepthPreference, depth).ignore();
  }
}

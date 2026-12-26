import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/design.dart';
import '../../renderers/code_highlighter.dart';
import '../../services/device_preferences.dart';
import '../model/editor_doc.dart';
import 'block_display.dart';
import 'cut_short.dart';
import 'editor_styles.dart';
import 'embed_card.dart';
import 'link_host.dart';
import 'note_blocks_view.dart';
import 'whole_display.dart' show isWholeComment;

/// The embedded notes folded on this device, by [NoteEmbedCard.choiceKey], the oldest first.
const foldedEmbedsPreference = Preference<List<String>>('embeds.folded', Saved.texts);

/// How many folded embeds are kept.
const maxFoldedEmbeds = 300;

/// An embedded note (or its part): its blocks as a note shows them, a long one cut after about ten
/// lines with Show All under them ([whole]: all of it). The chevron folds it to its name and two
/// lines, and opens it again: kept on this device, never in the note.
class NoteEmbedCard extends ConsumerWidget {
  const NoteEmbedCard({
    super.key,
    required this.note,
    required this.choiceKey,
    required this.highlighter,
    required this.whole,
    required this.onWhole,
    required this.onOpen,
    this.part,
  });

  final NoteEmbed note;

  /// The heading or block embedded; null: the note.
  final String? part;

  /// What its fold is kept under.
  final String choiceKey;
  final CodeHighlighter highlighter;
  final bool whole;
  final ValueChanged<bool> onWhole;
  final VoidCallback onOpen;

  /// The lines a long note shows at first.
  static const lines = 10;

  void _fold(WidgetRef ref, {required bool folded}) =>
      ref.read(devicePreferencesProvider.notifier).change((p) {
        final kept = [...p.get(foldedEmbedsPreference)]..remove(choiceKey);
        if (folded) kept.add(choiceKey);
        final over = kept.length - maxFoldedEmbeds;
        return p.withValue(foldedEmbedsPreference, over > 0 ? kept.sublist(over) : kept);
      }).ignore(); // a failed save was told already (`saveProblemsProvider`)

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final folded = ref.watch(foldedEmbedsPreference.provider.select((kept) => kept.contains(choiceKey)));
    final e = EditorStyles.of(context), scaler = MediaQuery.textScalerOf(context);
    final sides = EdgeInsets.symmetric(horizontal: e.gap * 1.25);
    return EmbedCard(
      icon: AppIcons.note,
      title: note.name,
      part: part,
      folded: folded,
      onFold: () => _fold(ref, folded: !folded),
      onOpen: onOpen,
      body: folded
          ? Padding(
              padding: sides.copyWith(bottom: e.gap),
              child: Text(
                embedSummary(note.text, e),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: e.body.copyWith(color: e.dim, fontSize: (e.body.fontSize ?? 17) * 0.85, height: 1.4),
              ),
            )
          : CutShort(
              height: e.lineHeight(e.body, scaler) * lines,
              whole: whole,
              fade: context.theme.colors.card,
              button: _More(whole: whole, onPress: () => onWhole(!whole)),
              child: Padding(
                padding: sides.copyWith(bottom: e.gap),
                child: NoteBlocksView(text: note.text, whole: highlighter),
              ),
            ),
    );
  }
}

/// Show All under a long note's start, Show Less under all of it.
class _More extends StatelessWidget {
  const _More({required this.whole, required this.onPress});

  final bool whole;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors, gap = context.tokens.gap;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: colors.border, width: context.theme.style.borderWidth),
        ),
      ),
      child: FTappable(
        key: const ValueKey('embed-more'),
        behavior: HitTestBehavior.opaque,
        onPress: onPress,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: gap * 4.5),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: gap / 2,
            children: [
              Text(
                whole ? 'Show Less' : 'Show All',
                style: context.text.sm.copyWith(color: colors.primary, fontWeight: FontWeight.w500),
              ),
              Icon(
                whole ? FLucideIcons.chevronUp : FLucideIcons.chevronDown,
                size: gap * 1.75,
                color: colors.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// [text]'s first words as they read, for two lines; one without words says what it holds
/// ("4 formulas").
String embedSummary(String text, EditorStyles e) {
  final words = StringBuffer(), held = <String, int>{};
  for (final (i, b) in splitBlocks(text).indexed) {
    if (b.kind case BlockKind.blank || BlockKind.frontmatter || BlockKind.rule) continue;
    if (isWholeComment(b)) continue;
    if (b.kind.isWhole) {
      final kind = switch (b.kind) {
        BlockKind.math => 'formula',
        BlockKind.table => 'table',
        BlockKind.code when b.language?.toLowerCase() == 'mermaid' => 'diagram',
        BlockKind.code => 'code block',
        _ => 'block',
      };
      held.update(kind, (n) => n + 1, ifAbsent: () => 1);
      continue;
    }
    final block = EditorBlock(i, b, 0);
    final shown = blockDisplay(block, blockStyle(b, e, active: false), e, active: false).span.toPlainText();
    final line = shown.replaceAll('\uFFFC', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (line.isEmpty) continue;
    words.write(words.isEmpty ? line : ' $line');
    if (words.length > 240) break;
  }
  if (words.isNotEmpty) return '$words';
  return held.isEmpty
      ? 'Empty'
      : [for (final MapEntry(:key, :value) in held.entries) '$value $key${value == 1 ? '' : 's'}'].join(', ');
}

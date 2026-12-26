import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';
import 'package:study/study.dart';

import '../design/design.dart';
import '../editor/editor.dart';
import 'study_marks.dart';

/// A card in the deck's list: its question, its answer under it (beside it when [wide]) in a softer
/// colour, and how it stands at the end (Known, Shaky, Missed, New). The answer is there but
/// covered while [hidden]: one sees how long it is, and the row keeps its size as it shows.
/// A tap ([onPress]) opens the card and closes it: [open], its answer is sharp and Edit and Delete
/// are under it. The menu (a long press, a right click) has them too. Long text wraps, cut short
/// with a fade past some lines. Keys: `deck-card-<index>`; in it `deck-hidden-answer` or
/// `deck-answer`, `deck-card-edit`, `deck-card-delete`.
class CardRow extends StatelessWidget with FTileMixin {
  const CardRow({
    super.key,
    required this.card,
    required this.record,
    required this.wide,
    required this.hidden,
    required this.open,
    required this.onPress,
    required this.onEdit,
    required this.onDelete,
  });

  final Flashcard card;
  final CardRecord record;
  final bool wide, hidden, open;
  final VoidCallback? onPress, onEdit, onDelete;

  void _menu(BuildContext context) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    showContextMenuBy(context, box.localToGlobal(Offset.zero) & box.size, [
      FItemGroup(
        children: [
          MenuAction(
            key: const Key('card-edit'),
            icon: AppIcons.edit,
            title: 'Edit Card',
            onPress: onEdit,
          ),
          MenuAction(
            key: const Key('card-delete'),
            icon: AppIcons.delete,
            title: 'Delete Card',
            destructive: true,
            onPress: onDelete,
          ),
        ],
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.tokens.scaling, gap = context.tokens.gap;
    final front = _Clamped(
      maxHeight: 100 * s,
      child: card.front.trim().isEmpty
          ? Text('No question', style: context.text.mutedSm)
          : NoteBlocksView(text: card.front, maxBlocks: 4),
    );
    final edit = onEdit, delete = onDelete;
    final back = SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Answer(
            hidden: hidden,
            child: _Clamped(
              maxHeight: 140 * s,
              child: card.back.trim().isEmpty
                  ? Text('No answer', style: context.text.mutedSm)
                  : NoteBlocksView(text: card.back, maxBlocks: 6),
            ),
          ),
          if (open && edit != null && delete != null)
            Padding(
              padding: EdgeInsets.only(top: gap),
              child: Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  _button(context, 'deck-card-edit', AppIcons.edit, 'Edit', edit),
                  _button(context, 'deck-card-delete', AppIcons.delete, 'Delete', delete),
                ],
              ),
            ),
        ],
      ),
    );
    final standing = record.standing;
    final dots = Padding(
      padding: EdgeInsets.only(top: 4 * s),
      child: Row(
        key: const Key('deck-card-standing'),
        mainAxisSize: MainAxisSize.min,
        spacing: 6 * s,
        children: [
          StudyDot(standing.color(context), size: 8),
          Text(
            standing.title,
            style: context.text.mutedXs.copyWith(
              color: standing == CardStanding.fresh ? null : standing.color(context),
            ),
          ),
        ],
      ),
    );
    return FTile.raw(
      onPress: onPress,
      onLongPress: onEdit == null ? null : () => _menu(context),
      onSecondaryPress: onEdit == null ? null : () => _menu(context),
      // A tile cuts each text at one line ("…"); a card's wrap.
      child: DefaultTextStyle.merge(
        overflow: TextOverflow.clip,
        child: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: context.tokens.padding,
                children: [
                  Expanded(flex: 2, child: front),
                  Expanded(flex: 3, child: back),
                  dots,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: gap,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: gap / 2,
                      children: [front, back],
                    ),
                  ),
                  dots,
                ],
              ),
      ),
    );
  }

  Widget _button(BuildContext context, String key, IconData icon, String label, VoidCallback onPress) =>
      ConstrainedBox(
        // Tall enough for a finger.
        constraints: BoxConstraints(minHeight: context.isTouch ? 44 : 0),
        child: FButton(
          key: Key(key),
          variant: .outline,
          size: .sm,
          mainAxisSize: .min,
          prefix: Icon(icon),
          onPress: onPress,
          child: Text(label),
        ),
      );
}

/// [child], cut at [maxHeight] with its last lines fading out (a box at its most is taken as cut).
class _Clamped extends StatelessWidget {
  const _Clamped({required this.maxHeight, required this.child});

  final double maxHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final fade = 24 * context.tokens.scaling;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        const shown = Color(0xFFFFFFFF), gone = Color(0x00FFFFFF);
        final cut = bounds.height >= maxHeight - 0.5;
        final edge = bounds.height <= 0 ? 0.0 : (fade / bounds.height).clamp(0.0, 1.0);
        return LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [shown, shown, if (cut) gone else shown],
          stops: [0, 1 - edge, 1],
        ).createShader(bounds);
      },
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: ClipRect(
          child: OverflowBox(
            alignment: AlignmentDirectional.topStart,
            minHeight: 0,
            maxHeight: double.infinity,
            fit: OverflowBoxFit.deferToChild,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// An answer in the list: a plain block over its place while [hidden] (a screen reader hears that it
/// is), fading to its words when it isn't.
class _Answer extends StatelessWidget {
  const _Answer({required this.hidden, required this.child});

  final bool hidden;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: hidden ? 'Answer hidden' : null,
      child: ExcludeSemantics(
        excluding: hidden,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: hidden ? 1 : 0),
          duration: context.motion(Motion.light),
          builder: (context, t, child) => DecoratedBox(
            decoration: BoxDecoration(
              color: context.theme.colors.foreground.withValues(alpha: 0.08 * t),
              borderRadius: context.theme.style.borderRadius.sm,
            ),
            child: Opacity(opacity: 1 - t, child: child),
          ),
          child: Opacity(
            key: Key(hidden ? 'deck-hidden-answer' : 'deck-answer'),
            opacity: 0.72,
            child: child,
          ),
        ),
      ),
    );
  }
}

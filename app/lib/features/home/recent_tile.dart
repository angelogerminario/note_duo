import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

import '../../design/design.dart';
import '../../editor/editor.dart';
import '../../services/services.dart';
import 'recent_kind.dart';

/// The top of a recent note as [NotePreview] shows it, read again when the note changes
/// (`changed`); empty when it can't be read. Only its first bytes become text: a note can be
/// megabytes long.
final recentPreviewProvider = FutureProvider.autoDispose
    .family<String, ({VaultPath path, DateTime changed, String title})>((ref, note) async {
      final session = ref.watch(openVaultProvider.select((s) => s.value));
      if (session == null) return '';
      try {
        return previewText(await readNoteTop(session.vault, note.path), title: note.title);
      } on VaultException {
        return '';
      }
    }, retry: (_, _) => null);

/// [recentPreviewProvider] of [note].
FutureProvider<String> recentPreviewOf(NoteSummary note) =>
    recentPreviewProvider((path: note.path, changed: note.modified, title: note.title));

/// A recent note on Home with room (internal 1275 and 1282): a card with its kind's icon and its title,
/// a line, and the note in miniature ([NotePreview]: its formatting, its pictures) fading out at the
/// foot. It lifts a little under the mouse and sinks while pressed. As big as it is given, or, when it
/// [fits], as tall as its note needs.
class RecentTile extends ConsumerStatefulWidget {
  const RecentTile(this.note, {super.key, required this.onPress, this.fits = false, this.small = false});

  final NoteSummary note;
  final VoidCallback onPress;

  /// As tall as the note's miniature, up to [_tallest] of it (the masonry's cards).
  final bool fits;

  /// The note smaller, two lines of title at most (a phone's row): more of it shows.
  final bool small;

  /// A card's width over its height.
  static const ratio = 0.82;

  /// The most of a note's miniature a card that [fits] shows.
  static const _tallest = 200.0;

  /// The width a miniature's lines are laid out for in a card whose width follows the page.
  static const _laidWidth = 136.0;

  @override
  ConsumerState<RecentTile> createState() => _RecentTileState();
}

class _RecentTileState extends ConsumerState<RecentTile> {
  /// The last text read: shown while a changed note is read again.
  String? _text;

  /// The miniature: a whole little note, not built again with its card (another note saved, the mouse
  /// over it).
  final _miniature = MadeOnce();

  @override
  Widget build(BuildContext context) {
    final note = widget.note;
    if (ref.watch(recentPreviewOf(note)).value case final text?) _text = text;
    final theme = context.theme;
    final colors = theme.colors;
    final gap = context.tokens.gap, side = gap * 1.5;
    final kind = recentKind(context, note.path);
    final style = context.text.sm.semiBold.copyWith(height: 1.25);
    final line = MediaQuery.textScalerOf(context).scale(style.fontSize ?? 14) * 1.25;
    final card = DecoratedBox(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: theme.style.borderRadius.lg,
        border: Border.all(color: colors.border),
        boxShadow: context.tokens.shadow(ShadowSize.xs),
      ),
      child: Padding(
        // A cut note ends on the card's border (1 wide), not over it: its fade is in the card's colour.
        padding: EdgeInsets.fromLTRB(side, side, side, widget.fits ? side : 1),
        child: Column(
          mainAxisSize: widget.fits ? .min : .max,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: gap * 0.75,
              children: [
                // In the middle of the title's first line.
                SizedBox(
                  height: line,
                  child: Center(
                    child: Icon(kind.icon, size: 15 * context.tokens.scaling, color: kind.color),
                  ),
                ),
                Expanded(
                  child: Text(
                    note.title,
                    maxLines: widget.small ? 2 : 3,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
              ],
            ),
            // A note with nothing under its title is its title alone.
            if (!widget.fits || _shown.trim().isNotEmpty) ...[
              Padding(
                padding: EdgeInsets.symmetric(vertical: gap),
                child: const Rule(),
              ),
              if (widget.fits) _preview() else Expanded(child: _preview()),
            ],
          ],
        ),
      ),
    );
    return FTappable.static(
      semanticsLabel: '${note.title}, ${kind.label}',
      excludeSemantics: true,
      onPress: widget.onPress,
      builder: (context, variants, child) => AnimatedScale(
        scale: variants.contains(FTappableVariant.pressed)
            ? 0.97
            : (variants.contains(FTappableVariant.hovered) ? 1.02 : 1),
        duration: context.motion(Motion.light),
        curve: Motion.ease,
        child: child,
      ),
      child: card,
    );
  }

  /// The note's top; until it is read the index's first lines, unseen, so the card has about its
  /// height from the start.
  String get _shown => _text ?? widget.note.excerpt;

  Widget _preview() {
    final read = _text != null, text = _shown, path = widget.note.path;
    final small = widget.small, fits = widget.fits;
    final size = (context.text.xs.fontSize ?? 12) * (small ? 0.6 : 0.75), card = context.theme.colors.card;
    return _miniature(
      (path, text, read, small, fits, size, card),
      () => Opacity(
        opacity: read ? 1 : 0,
        child: CustomPaint(
          foregroundPainter: _FadeOut(card, below: fits ? RecentTile._tallest : 0),
          // The fade ends under the note's cut: on the same line, a row of its pixels stayed unfaded.
          child: Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: RepaintBoundary(
              // Unread, only a card that fits needs the lines, for its height: the others would build
              // a note nobody sees.
              child: read || fits
                  ? NotePreview(
                      text: text,
                      textSize: size,
                      maxHeight: fits ? RecentTile._tallest : null,
                      laidWidth: small ? null : RecentTile._laidWidth,
                      embed: WorkspaceLinks(ProviderScope.containerOf(context, listen: false), path).embed,
                    )
                  : const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }
}

/// The card's colour coming over the foot of its note: what a mask would show, without a layer of its
/// own for each card.
class _FadeOut extends CustomPainter {
  const _FadeOut(this.color, {required this.below});

  final Color color;

  /// A note less tall than this isn't cut: nothing fades.
  final double below;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.height < below) return;
    final bounds = Offset.zero & size;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.6, 0.95],
          colors: [color.withValues(alpha: 0), color],
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(_FadeOut old) => old.color != color || old.below != below;
}

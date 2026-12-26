import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import 'picture_bytes.dart';
import 'picture_ground.dart';

/// The folder's pictures in a row, small squares, a ring round the one shown, which is in the middle. A tap
/// shows one. Scrolled, the one that comes to the middle is shown, and the row stops on one.
class PictureStrip extends StatefulWidget {
  const PictureStrip({
    super.key,
    required this.pictures,
    required this.shown,
    required this.onShow,
    required this.onScrolledTo,
  });

  final List<VaultPath> pictures;
  final int shown;
  final ValueChanged<int> onShow;

  /// The row was scrolled to another: every [_PictureStripState._every] at most while it goes on.
  final ValueChanged<int> onScrolledTo;

  /// A square, and what it takes in the row; the ring is outside the square.
  static const square = 44.0, _ring = 2.0, height = square + 4 * _ring, _step = height + 4;

  /// What [count] pictures take.
  static double widthOf(int count) => count * _step;

  @override
  State<PictureStrip> createState() => _PictureStripState();
}

class _PictureStripState extends State<PictureStrip> {
  late final _scroll = ScrollController(initialScrollOffset: widget.shown * PictureStrip._step)
    ..addListener(_scrolled);

  /// How often the big picture follows a row on its way: a fast one passes many.
  static const _every = Duration(milliseconds: 80);
  Timer? _telling;

  /// The one in the middle of a row being scrolled; null: it rests on the one shown.
  int? _middle;

  /// The row's own way to the one shown, the last begun; null: none.
  Object? _gliding;

  bool get _moving => _scroll.hasClients && _scroll.position.isScrollingNotifier.value;

  @override
  void didUpdateWidget(PictureStrip old) {
    super.didUpdateWidget(old);
    if (old.shown == widget.shown || (_middle != null && _moving)) return;
    _middle = null;
    if (_scroll.hasClients) unawaited(_glide());
  }

  Future<void> _glide() async {
    final way = _gliding = Object();
    await _scroll.position.glideTo(widget.shown * PictureStrip._step, context.glide);
    if (_gliding == way) _gliding = null;
  }

  void _scrolled() {
    if (_gliding != null) return;
    final at = (_scroll.offset / PictureStrip._step).round().clamp(0, widget.pictures.length - 1);
    if (at == (_middle ?? widget.shown)) return;
    setState(() => _middle = at);
    unawaited(context.theme.hapticFeedback.selectionClick());
    _telling ??= Timer(_every, _tell);
  }

  void _tell() {
    _telling?.cancel();
    _telling = null;
    if (_middle case final at? when at != widget.shown) widget.onScrolledTo(at);
  }

  bool _rested(ScrollEndNotification _) {
    if (_middle == null) return false;
    _tell();
    // Else the ring stays until the one shown is told ([didUpdateWidget]).
    if (_middle == widget.shown) setState(() => _middle = null);
    return false;
  }

  /// A finger on a row going to the one shown has it.
  bool _taken(ScrollStartNotification start) {
    if (start.dragDetails != null) _gliding = null;
    return false;
  }

  @override
  void dispose() {
    _telling?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    key: const Key('picture-strip'),
    height: PictureStrip.height,
    child: NotificationListener<ScrollStartNotification>(
      onNotification: _taken,
      child: NotificationListener<ScrollEndNotification>(
        onNotification: _rested,
        child: LayoutBuilder(
          builder: (context, box) => ListView.builder(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            physics: const StepScrollPhysics(PictureStrip._step),
            // Room at both ends: the first and the last come to the middle too.
            padding: EdgeInsets.symmetric(horizontal: math.max(0, (box.maxWidth - PictureStrip._step) / 2)),
            itemExtent: PictureStrip._step,
            itemCount: widget.pictures.length,
            itemBuilder: (context, i) => _small(i),
          ),
        ),
      ),
    ),
  );

  Widget _small(int i) {
    final shown = i == (_middle ?? widget.shown);
    return Center(
      child: FTappable(
        key: ValueKey('picture-${widget.pictures[i].name}'),
        semanticsLabel: widget.pictures[i].name,
        selected: shown,
        onPress: () => widget.onShow(i),
        builder: (context, variants, child) => AnimatedContainer(
          duration: context.motion(Motion.light),
          padding: const EdgeInsets.all(PictureStrip._ring),
          decoration: BoxDecoration(
            color: variants.contains(FTappableVariant.hovered) && !shown ? context.theme.colors.border : null,
            borderRadius: BorderRadius.all(context.tokens.corner(12)),
            border: Border.all(
              color: context.theme.colors.primary.withValues(alpha: shown ? 1 : 0),
              width: PictureStrip._ring,
            ),
          ),
          child: child,
        ),
        child: _Small(path: widget.pictures[i]),
      ),
    );
  }
}

class _Small extends ConsumerWidget {
  const _Small({required this.path});

  final VaultPath path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = ref.watch(pictureBytesProvider(path)).value, colors = context.theme.colors;
    final sheet = ref.watch(pictureGroundProvider(path)).value;
    final none = Center(child: Icon(itemIcon(path.kind), size: 14, color: colors.mutedForeground));
    final corners = BorderRadius.all(context.tokens.corner(8));
    return Container(
      width: PictureStrip.square,
      height: PictureStrip.square,
      foregroundDecoration: BoxDecoration(
        borderRadius: corners,
        border: Border.all(color: colors.foreground.withValues(alpha: 0.08)),
      ),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: corners, color: sheet ?? colors.secondary),
      // On a sheet all of it shows, a photo fills its room.
      padding: sheet == null ? null : const EdgeInsets.all(4),
      child: switch (bytes) {
        null => none,
        _ when path.kind == VaultItemKind.drawing => SvgPicture.memory(
          bytes,
          errorBuilder: (_, _, _) => none,
        ),
        _ => Image(
          image: CappedImage.memory(
            bytes,
            height: (PictureStrip.square * MediaQuery.devicePixelRatioOf(context)).round() * 2,
          ),
          fit: sheet == null ? BoxFit.cover : BoxFit.contain,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => none,
        ),
      },
    );
  }
}

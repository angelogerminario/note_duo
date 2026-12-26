import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// − · 85 % · + in a canvas's corner: zooms the board out and in; the number zooms to fit.
class ZoomPill extends StatelessWidget {
  const ZoomPill({super.key, required this.scale, required this.onZoom, required this.onFit});

  final double scale;
  final ValueChanged<double> onZoom;
  final VoidCallback onFit;

  static const height = 40.0, _side = 36.0, _number = 56.0;
  static const width = 2 * _side + _number;

  @override
  Widget build(BuildContext context) => CornerSurface(
    key: const Key('zoom-pill'),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CornerPart(
          key: const Key('zoom-out'),
          label: 'Zoom Out',
          width: _side,
          onPress: () => onZoom(0.8),
          child: const Icon(FLucideIcons.minus, size: 16),
        ),
        toolbarTip(
          'Zoom to Fit',
          CornerPart(
            key: const Key('zoom-fit'),
            label: 'Zoom to Fit',
            width: _number,
            onPress: onFit,
            child: Text(
              '${(scale * 100).round()} %',
              key: const Key('zoom-value'),
              maxLines: 1,
              style: context.text.sm.medium.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
        ),
        CornerPart(
          key: const Key('zoom-in'),
          label: 'Zoom In',
          width: _side,
          onPress: () => onZoom(1.25),
          child: const Icon(AppIcons.add, size: 16),
        ),
      ],
    ),
  );
}

/// A part to press of a corner card.
class CornerPart extends StatelessWidget {
  const CornerPart({
    super.key,
    required this.label,
    required this.onPress,
    required this.child,
    this.width = double.infinity,
    this.height = ZoomPill.height,
  });

  final String label;

  /// Greyed without.
  final VoidCallback? onPress;
  final Widget child;
  final double width, height;

  @override
  Widget build(BuildContext context) => FTappable(
    semanticsLabel: label,
    onPress: onPress,
    builder: (context, variants, child) {
      final lit =
          onPress != null &&
          (variants.contains(FTappableVariant.pressed) || variants.contains(FTappableVariant.hovered));
      final colors = context.theme.colors;
      return ColoredBox(
        color: lit ? colors.secondary : colors.secondary.withValues(alpha: 0),
        child: SizedBox(width: width, height: height, child: child),
      );
    },
    child: ExcludeSemantics(
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: IconTheme.merge(
            data: IconThemeData(
              color: onPress == null ? context.tokens.greyed : context.theme.colors.foreground,
            ),
            child: child,
          ),
        ),
      ),
    ),
  );
}

/// The toolbar's surface around a smaller thing.
class CornerSurface extends StatelessWidget {
  const CornerSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors, radius = ToolbarMetrics.barRadius(context);
    return Container(
      foregroundDecoration: ShapeDecoration(
        shape: RoundedSuperellipseBorder(
          borderRadius: radius,
          side: BorderSide(color: colors.border),
        ),
      ),
      child: ClipRSuperellipse(
        borderRadius: radius,
        child: ColoredBox(color: colors.background, child: child),
      ),
    );
  }
}

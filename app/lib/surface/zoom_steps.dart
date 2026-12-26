import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// − Fit +, as buttons of a page's bottom bar: zooms a PDF or a picture out and in; the number zooms to fit.
class ZoomSteps extends StatelessWidget {
  const ZoomSteps({
    super.key,
    required this.scale,
    required this.onZoom,
    required this.onFit,
    required this.fits,
  });

  final double scale;
  final ValueChanged<double> onZoom;
  final VoidCallback onFit;

  /// The view fits now: "Fit" in the number's place.
  final bool fits;

  static const _button = 40.0, _number = 56.0;
  static const width = 2 * _button + _number;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ToolbarButton(
        key: const Key('zoom-out'),
        icon: const Icon(FLucideIcons.minus),
        label: 'Zoom Out',
        onPress: () => onZoom(0.8),
      ),
      ToolbarButton(
        key: const Key('zoom-fit'),
        label: 'Zoom to Fit',
        width: _number,
        onPress: onFit,
        icon: Text(
          fits ? 'Fit' : '${(scale * 100).round()} %',
          key: const Key('zoom-value'),
          maxLines: 1,
          style: context.text.sm.medium.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      ),
      ToolbarButton(
        key: const Key('zoom-in'),
        icon: const Icon(AppIcons.add),
        label: 'Zoom In',
        onPress: () => onZoom(1.25),
      ),
    ],
  );
}

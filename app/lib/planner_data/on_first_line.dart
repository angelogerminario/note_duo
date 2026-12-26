import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/widgets.dart';

/// [child] in the middle of the first line of words in [style] beside it, at any text size.
class OnFirstLine extends StatelessWidget {
  const OnFirstLine({super.key, required this.style, required this.child});

  final TextStyle style;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: MediaQuery.textScalerOf(context).scale(style.fontSize ?? 16) * (style.height ?? 1.2),
    child: OverflowBox(
      minHeight: 0,
      maxHeight: double.infinity,
      fit: OverflowBoxFit.deferToChild,
      child: child,
    ),
  );
}

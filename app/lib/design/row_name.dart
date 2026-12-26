import 'package:flutter/widgets.dart';

/// A sidebar row's name on one line, cut with "…" when it is too long. forui sets these rows' text in
/// a line exactly as tall as the letters' size, and a cut text is clipped to its line: g, p and y lost
/// their feet. Here the text has a taller line and the row the same height as before.
class RowName extends StatelessWidget {
  const RowName(this.name, {super.key, this.style});

  final String name;

  /// Over the row's own.
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final own = DefaultTextStyle.of(context).style.merge(style);
    return SizedBox(
      height: MediaQuery.textScalerOf(context).scale(own.fontSize ?? 14) * (own.height ?? 1),
      child: OverflowBox(
        maxHeight: double.infinity,
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: own.copyWith(height: 1.5, leadingDistribution: TextLeadingDistribution.even),
        ),
      ),
    );
  }
}

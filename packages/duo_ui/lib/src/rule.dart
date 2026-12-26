import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

/// A 1 px line in the border colour (or [color]) between parts of the app's chrome (the tab
/// strip, the page header, the page; the columns). forui's `FDivider` is for content, with a
/// margin of its own.
class Rule extends StatelessWidget {
  const Rule({super.key, this.vertical = false, this.color});

  /// A line from top to bottom (between columns) rather than across.
  final bool vertical;

  /// Its colour; null: the theme's border.
  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: vertical ? 1 : null,
    height: vertical ? null : 1,
    child: ColoredBox(color: color ?? context.theme.colors.border),
  );
}

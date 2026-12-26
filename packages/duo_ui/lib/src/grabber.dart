import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

/// The grabber on top of a sheet (`openPanel` in a compact window): a 36 × 5 pill in the
/// border colour, iOS's. The calendar's fold pulls with the same one.
class Grabber extends StatelessWidget {
  const Grabber({super.key});

  static const width = 36.0, height = 5.0;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(color: context.theme.colors.border, borderRadius: BorderRadius.circular(3)),
  );
}

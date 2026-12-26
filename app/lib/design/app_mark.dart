import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The app's icon (`app/icon/NoteDuo.icon`: the cat on its blue), drawn at any [size] beside the
/// app's name. Its colours are the icon's own, whatever the theme.
class AppMark extends StatelessWidget {
  const AppMark({super.key, required this.size});

  final double size;

  static const _blue = Color(0xFF2D63D4), _light = Color(0xFF5D8AE6);

  static const _cat =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 800 800"><path fill-rule="evenodd" '
      'd="M197.4 715.8C256.6 746 323 761.8 389.5 763.1H400C467.1 763.1 533.6 748.7 594.1 719.7C649.3 693.4 '
      '699.3 653.9 736.2 604.6C778.3 548 800 480.2 800 409.8V80.2C800 49.3 769.1 28.9 740.8 40.1L590.8 '
      '102.6C580.9 106.5 569.7 107.2 559.9 103.3C511.2 84.2 457.2 74.3 400 74.3C342.8 74.3 288.8 84.8 240.1 '
      '103.3C230.3 107.2 219.1 106.5 209.2 102.6L59.2 42.1C30.9 30.2 0 51.3 0 82.2V418.4C0 483.5 21.1 546.7 '
      '58.6 599.3C94.1 648.7 142.8 688.1 197.4 715.8ZM546.1 348.2C594.1 348.2 611.8 407.8 611.8 443.9C611.8 '
      '480.1 590.8 539.7 546.1 539.7C501.3 539.7 480.3 480.5 480.3 443.9C480.3 407.4 498 348.2 546.1 '
      '348.2ZM253.9 348.2C205.9 348.2 188.2 407.8 188.2 443.9C188.2 480.1 209.2 539.7 253.9 539.7C298.7 '
      '539.7 319.7 480.5 319.7 443.9C319.7 407.4 302 348.2 253.9 348.2Z"/></svg>';

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.15),
      decoration: ShapeDecoration(
        gradient: const LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment(0, -0.4),
          colors: [_blue, _light],
        ),
        shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(size * 0.26)),
      ),
      child: SvgPicture.string(_cat, colorFilter: const ColorFilter.mode(Color(0xFFE6EAF3), BlendMode.srcIn)),
    ),
  );
}

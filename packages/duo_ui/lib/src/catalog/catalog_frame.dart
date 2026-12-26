import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../floating_bars.dart';
import '../text_styles.dart';
import '../tokens.dart';

/// A small screen on the page, for the pieces that float over one or fill it: [child] over a few
/// lines of text, in a frame at most a phone wide, with a window size and bars of its own.
class CatalogFrame extends StatefulWidget {
  const CatalogFrame({super.key, this.height = 160, this.words = true, required this.child});

  final double height;

  /// Text under [child], for what is seen through.
  final bool words;
  final Widget child;

  @override
  State<CatalogFrame> createState() => _CatalogFrameState();
}

class _CatalogFrameState extends State<CatalogFrame> {
  final _bars = FloatingBars();

  @override
  void dispose() {
    _bars.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ShapeBorder shape({BorderSide side = BorderSide.none}) =>
        RoundedSuperellipseBorder(borderRadius: BorderRadius.all(context.tokens.corner(12)), side: side);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 420, maxHeight: widget.height),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: ShapeDecoration(
            shape: shape(side: BorderSide(color: context.theme.colors.border)),
          ),
          child: ClipPath(
            clipper: ShapeBorderClipper(shape: shape()),
            child: LayoutBuilder(builder: (context, constraints) => _screen(context, constraints.biggest)),
          ),
        ),
      ),
    );
  }

  Widget _screen(BuildContext context, Size size) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      size: size,
      padding: EdgeInsets.zero,
      viewPadding: EdgeInsets.zero,
      viewInsets: EdgeInsets.zero,
    ),
    child: FloatingBarsScope(
      bars: _bars,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (widget.words)
            ExcludeSemantics(
              child: OverflowBox(
                alignment: Alignment.topLeft,
                maxHeight: double.infinity,
                child: Padding(
                  padding: EdgeInsets.all(context.tokens.padding),
                  child: Text(_lorem, style: context.text.mutedSm),
                ),
              ),
            ),
          widget.child,
        ],
      ),
    ),
  );
}

const _lorem =
    'The page under it: plan the week, then the trip. Book the train before Friday; ask Ana about '
    'the keys. Read the two chapters left, and write down what is worth keeping. Buy bread, '
    'oranges and a new notebook. Call the dentist. Water the plants on the balcony twice. '
    'The meeting moved to Thursday at four: bring the drawings and the list of open questions.';

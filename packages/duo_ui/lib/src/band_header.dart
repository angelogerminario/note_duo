import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart' show FLucideIcons;

import 'chrome_button.dart';
import 'rule.dart';
import 'text_styles.dart';
import 'tokens.dart';
import 'top_band.dart';

/// A pushed page's header: ‹ and the [title] over a line, in the phone's top bar ([TopBand]), its ‹ where
/// a note's is. The title is in the middle, or beside ‹ with the camera in the corner (the folded iPhone
/// Duo).
class BandHeader extends StatelessWidget {
  const BandHeader({
    super.key,
    required this.title,
    this.onBack,
    this.backKey,
    this.closes = false,
    this.suffixes = const [],
  });

  final String title;

  /// Goes back; null where there is nothing to go back to.
  final VoidCallback? onBack;
  final Key? backKey;

  /// × instead of ‹: the page is left, not stepped back from (a browser, which has its own ‹).
  final bool closes;

  /// At the bar's end, [TopBand.rowButton] big.
  final List<Widget> suffixes;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding:
            TopBand.paddingOf(context) +
            EdgeInsets.symmetric(horizontal: context.tokens.gap / 2),
        child: SizedBox(
          height: TopBand.rowHeightOf(context),
          child: NavigationToolbar(
            centerMiddle: !TopBand.inRowOf(context),
            middleSpacing: context.tokens.gap,
            leading: switch (onBack) {
              final back? => Center(
                widthFactor: 1,
                child: ChromeButton(
                  key: backKey,
                  icon: closes ? FLucideIcons.x : FLucideIcons.chevronLeft,
                  semanticsLabel: closes ? 'Close' : 'Back',
                  size: TopBand.rowButton,
                  onPress: back,
                ),
              ),
              null => null,
            },
            middle: Semantics(
              header: true,
              child: Text(
                title,
                style: context.text.md.semiBold.copyWith(height: 1.3),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            trailing: suffixes.isEmpty ? null : Row(mainAxisSize: MainAxisSize.min, children: suffixes),
          ),
        ),
      ),
      const Rule(),
    ],
  );
}

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

/// A link in a form or a panel ("Create a token on github.com", "Install Note Duo on it"): a
/// small ghost button at the start of the line whose words wrap on a narrow window or with
/// large text, where a button's label would run past its edge.
class LinkAction extends StatelessWidget {
  const LinkAction({super.key, required this.label, required this.onPress, this.icon});

  final String label;
  final VoidCallback? onPress;

  /// After the words: `externalLink` for a page that opens in the browser.
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: FButton(
      variant: .ghost,
      size: .sm,
      mainAxisSize: .min,
      onPress: onPress,
      suffix: icon == null ? null : Icon(icon),
      child: Flexible(child: Text(label)),
    ),
  );
}

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

/// Delete beside a sheet's other buttons: a red bin in a box, no words.
class DeleteButton extends StatelessWidget {
  const DeleteButton({super.key, required this.onPress});

  final VoidCallback? onPress;

  @override
  Widget build(BuildContext context) => FButton.icon(
    variant: .outline,
    semanticsLabel: 'Delete',
    onPress: onPress,
    child: Icon(FLucideIcons.trash2, color: onPress == null ? null : context.theme.colors.destructive),
  );
}

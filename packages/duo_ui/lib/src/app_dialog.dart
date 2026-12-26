import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'dimmed_routes.dart';
import 'status_labels.dart';

// Dialogs: forui's dialog route and frame. forui's `FDialog` is only the frame since 0.20: the
// layout of its title, body and buttons is a snippet the app owns, here [AppDialog].

/// Shows the dialog [builder] makes (an [AppDialog], or an [FDialog] of its own), above every
/// screen and sheet. Close it with `Navigator.of(context).pop(value)` from inside.
///
/// Without [dims] the app behind stays as it is (a look being tried on it).
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool dims = true,
}) => showDimmedDialog<T>(
  context: context,
  useRootNavigator: true,
  dims: dims,
  builder: (context, _) => builder(context),
);

/// A message with one OK (something to know, nothing to choose): what went wrong, mostly.
/// [key] is the dialog's.
Future<void> showMessage(BuildContext context, {required String title, required String message, Key? key}) =>
    showAppDialog<void>(
      context: context,
      builder: (dialog) => AppDialog(
        key: key,
        title: Text(title),
        body: Text(message),
        actions: [DialogButton(label: 'OK', primary: true, onPress: () => Navigator.of(dialog).pop())],
      ),
    );

/// Asks before [action] (its button; red when [destructive]) in a dialog: [title] the question,
/// [message] what it does. Whether it was chosen (a tap outside is a no). Keys: `<id>-cancel`
/// and `<id>-confirm`.
Future<bool> askConfirm(
  BuildContext context, {
  required String id,
  required String title,
  required String message,
  required String action,
  bool destructive = false,
}) async =>
    await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AppDialog(
        title: Text(title),
        body: Text(message),
        actions: [
          DialogButton.cancel(key: Key('$id-cancel')),
          DialogButton(
            key: Key('$id-confirm'),
            label: action,
            primary: !destructive,
            destructive: destructive,
            onPress: () => Navigator.of(dialog).pop(true),
          ),
        ],
      ),
    ) ??
    false;

/// forui's dialog in the snippet's layout: [title], [body], then [actions] at the end. Its
/// entrance follows the route it is shown in. Keeps clear of the keyboard.
class AppDialog extends StatelessWidget {
  const AppDialog({super.key, required this.title, this.body, required this.actions});

  final Widget title;
  final Widget? body;

  /// The buttons, the main one last.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => FDialog(
    animation: ModalRoute.of(context)?.animation,
    builder: (context, style) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          DefaultTextStyle.merge(style: style.titleTextStyle, child: title),
          if (body case final body?) DefaultTextStyle.merge(style: style.bodyTextStyle, child: body),
          const SizedBox(height: 8),
          Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: actions),
        ],
      ),
    ),
  );
}

/// A dialog's button: outline, or filled when [primary], red when [destructive]. Its width
/// is its label's. Without [onPress] it is off.
class DialogButton extends StatelessWidget {
  const DialogButton({
    super.key,
    required this.label,
    required this.onPress,
    this.primary = false,
    this.destructive = false,
    this.busy = false,
  }) : _closes = false;

  /// Closes the dialog it is in, with no value.
  const DialogButton.cancel({super.key, this.label = 'Cancel'})
    : onPress = null,
      primary = false,
      destructive = false,
      busy = false,
      _closes = true;

  final String label;
  final VoidCallback? onPress;
  final bool primary, destructive, _closes;

  /// What it does is being done: it is off, a spinner before its words.
  final bool busy;

  @override
  Widget build(BuildContext context) => FButton(
    variant: destructive
        ? .destructive
        : primary
        ? .primary
        : .outline,
    mainAxisSize: .min,
    prefix: busy ? const ButtonSpinner() : null,
    onPress: _closes
        ? () => Navigator.of(context).pop()
        : busy
        ? null
        : onPress,
    child: Text(label),
  );
}

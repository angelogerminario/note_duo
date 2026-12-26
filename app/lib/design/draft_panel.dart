import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';

/// What a sheet closed without its buttons leaves: what was typed, null when nothing would be lost.
class DraftLeft<T extends Object> {
  T? Function()? unsaved;
}

/// A sheet to type in (a window with room), begun with [draft]. Closed with words not saved, by a
/// swipe or a tap beside it, it asks [question] ([id]: its buttons' keys); kept, it opens again with
/// them.
Future<void> openDraftPanel<T extends Object>(
  BuildContext context, {
  required String title,
  required String id,
  required String question,
  required T draft,
  required Widget Function(T shown, DraftLeft<T> left) builder,
}) async {
  // The app's own pages: what it was opened from may be gone when it opens again.
  final at = Navigator.of(context).context;
  final left = DraftLeft<T>();
  var shown = draft;
  while (true) {
    await openPanel<void>(at, title: title, (_) => builder(shown, left));
    final unsaved = left.unsaved?.call();
    if (unsaved == null || !at.mounted) return;
    if (await askDiscard(at, id: id, question: question) || !at.mounted) return;
    shown = unsaved;
  }
}

/// Whether what was typed goes; anything but Discard keeps it.
Future<bool> askDiscard(BuildContext context, {required String id, required String question}) async =>
    await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AppDialog(
        title: Text(question),
        body: const Text('You haven’t saved this.'),
        actions: [
          DialogButton(
            key: Key('$id-keep'),
            label: 'Keep Editing',
            onPress: () => Navigator.of(dialog).pop(false),
          ),
          DialogButton(
            key: Key('$id-discard'),
            label: 'Discard',
            destructive: true,
            onPress: () => Navigator.of(dialog).pop(true),
          ),
        ],
      ),
    ) ??
    false;

/// A sheet's Cancel with words not saved: a menu under [button], [discard] in red ([onDiscard]) or
/// going on.
void askAtCancel(BuildContext button, {required String discard, required VoidCallback onDiscard}) =>
    showMenuOverlay(
      context: button,
      key: const Key('cancel-menu'),
      menu: [
        FItemGroup(
          children: [
            MenuAction(
              key: const Key('cancel-discard'),
              title: discard,
              destructive: true,
              onPress: onDiscard,
            ),
            MenuAction(key: const Key('cancel-keep'), title: 'Keep Editing', onPress: () {}),
          ],
        ),
      ],
    );

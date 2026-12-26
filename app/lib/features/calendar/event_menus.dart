import 'package:flutter/widgets.dart';

import '../../design/design.dart';

// Which times of a repeating event a change is for: asked by a menu at the button pressed. A note's
// series takes this one or all; a device's or a server's calendar this one or the ones after it too.

/// Saving a repeating event asks here. [onAll]: all of [title]'s times.
void askWhichToSave(
  BuildContext button, {
  required VoidCallback onOne,
  VoidCallback? onFollowing,
  VoidCallback? onAll,
  String title = '',
}) => _ask(button, 'save', [
  ('one', 'Save for This Event Only', onOne),
  if (onFollowing != null) ('following', 'Save for Future Events', onFollowing),
  if (onAll != null) ('all', 'Save for All “$title”', onAll),
]);

/// Deleting a repeating event asks here. [onAll]: all of [title]'s times.
void askWhichToDelete(
  BuildContext button, {
  required VoidCallback onOne,
  VoidCallback? onFollowing,
  VoidCallback? onAll,
  String title = '',
}) => _ask(button, 'delete', [
  ('one', 'Delete This Event Only', onOne),
  if (onFollowing != null) ('following', 'Delete All Future Events', onFollowing),
  if (onAll != null) ('all', 'Delete All “$title”', onAll),
]);

/// The menu `<verb>-menu`, its rows `<verb>-<which>`; more than this one deleted is red.
void _ask(BuildContext button, String verb, List<(String, String, VoidCallback)> choices) => showMenuOverlay(
  context: button,
  key: Key('$verb-menu'),
  menu: [
    FItemGroup(
      children: [
        for (final (which, words, onPress) in choices)
          MenuAction(
            key: Key('$verb-$which'),
            title: words,
            destructive: verb == 'delete' && which != 'one',
            onPress: onPress,
          ),
      ],
    ),
  ],
);

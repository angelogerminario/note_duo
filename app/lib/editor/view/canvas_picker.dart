import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import 'link_host.dart';

/// One of the vault's canvases, picked for the slash menu's Embed canvas: the quick switcher's
/// dialog over them, the folder at a row's end. Its link text; null when the dialog closes.
Future<String?> pickCanvas(BuildContext context, LinkHost links) async {
  String? picked;
  await showCommandDialog(
    context: context,
    title: 'Embed a Canvas',
    hint: 'Find a canvas',
    empty: 'No canvases',
    results: (query) async* {
      List<LinkSuggestion> found;
      try {
        found = await links.suggestCanvases(query);
      } on Object {
        found = const []; // a closed index while the vault switches
      }
      yield [
        (
          label: null,
          entries: [
            for (final c in found)
              CommandEntry(
                key: ValueKey('canvas ${c.insert}'),
                icon: AppIcons.canvas,
                title: Text(c.title),
                details: c.detail == null
                    ? null
                    : Text(c.detail!, maxLines: 1, overflow: TextOverflow.ellipsis),
                onPress: () => picked = c.insert,
              ),
          ],
        ),
      ];
    },
  );
  return picked;
}

#ifndef RUNNER_PASTEBOARD_H_
#define RUNNER_PASTEBOARD_H_

#include <flutter_linux/flutter_linux.h>

// `noteduo/pasteboard` (lib/platform/pasteboard.dart): the pictures and files on the clipboard,
// which Flutter's Clipboard (text only) can't read.
// - `hasFiles`: whether it holds files copied in a file manager, or a picture and no text.
// - `files`: them.
// And the primary selection (lib/platform/primary_selection.dart), the text a middle click pastes:
// - `primary`: its text, or null.
// - `setPrimary` text: the mouse selected it here.
void pasteboard_register(FlView* view);

#endif  // RUNNER_PASTEBOARD_H_

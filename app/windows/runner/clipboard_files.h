#ifndef RUNNER_CLIPBOARD_FILES_H_
#define RUNNER_CLIPBOARD_FILES_H_

#include <flutter/encodable_value.h>
#include <windows.h>

// What `noteduo/pasteboard` answers (lib/platform/pasteboard.dart): the pictures and files on the
// clipboard, which Flutter's Clipboard (text only) can't read.

// Whether it holds files copied in Explorer, or a picture and no text.
bool ClipboardHasFiles();

// Them; |owner| is the window that asks.
flutter::EncodableList ClipboardFiles(HWND owner);

#endif  // RUNNER_CLIPBOARD_FILES_H_

#ifndef RUNNER_APP_CHANNELS_H_
#define RUNNER_APP_CHANNELS_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <vector>

// The app's own calls to Windows (internal PLAN §5.5):
// - `noteduo/window` (lib/platform/window_chrome.dart): `layout` answers nothing, so the window
//   keeps Windows' title bar (internal 1339); `dark` (bool): the title bar's look; `present`
//   brings the window to the front.
// - `noteduo/pasteboard`: `hasFiles`, `files` (clipboard_files.h).
// - `noteduo/vault_access`: `reveal` {path, folder}: selected in Explorer; `open` {path}: in the
//   file's own app. Both answer whether it went. The channel's folder calls aren't here: a path is
//   all a folder needs (desktop_folders.dart).
class AppChannels {
 public:
  AppChannels(HWND window, flutter::BinaryMessenger* messenger);

 private:
  std::vector<std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>> channels_;
};

// Shows |window|, minimized or behind others, in front.
void PresentWindow(HWND window);

#endif  // RUNNER_APP_CHANNELS_H_

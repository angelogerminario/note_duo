#ifndef RUNNER_CHANNEL_FILES_H_
#define RUNNER_CHANNEL_FILES_H_

#include <flutter/encodable_value.h>
#include <windows.h>

#include <cstdint>
#include <string>
#include <vector>

// Files and pictures as the `noteduo/pasteboard` and `noteduo/drop` channels send them
// (lib/platform/pasteboard.dart, external_drop.dart): {bytes | path, extension, image, name?}.

// The paths in a drop's or a clipboard's CF_HDROP.
std::vector<std::wstring> PathsIn(HDROP drop);

// The files among |paths| (no folders): with their |bytes|, or by their path (Dart reads it only
// if it is attached).
flutter::EncodableList ChannelFiles(const std::vector<std::wstring>& paths, bool bytes);

// |paths| as they are, folders too.
flutter::EncodableList ChannelPaths(const std::vector<std::wstring>& paths);

// A picture's own bytes (a PNG).
flutter::EncodableValue ChannelPicture(std::vector<uint8_t> png);

#endif  // RUNNER_CHANNEL_FILES_H_

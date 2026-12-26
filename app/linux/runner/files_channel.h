#ifndef RUNNER_FILES_CHANNEL_H_
#define RUNNER_FILES_CHANNEL_H_

#include <flutter_linux/flutter_linux.h>

// `noteduo/vault_access`'s `reveal` {path, folder} (lib/platform/file_reveal.dart): the file or
// folder selected in the desktop's file manager, else its folder opened; whether it went. The
// channel's folder calls aren't here: a path is all a folder needs (desktop_folders.dart).
void files_channel_register(GtkWindow* window, FlView* view);

#endif  // RUNNER_FILES_CHANNEL_H_

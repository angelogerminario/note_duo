#ifndef RUNNER_CHANNEL_FILES_H_
#define RUNNER_CHANNEL_FILES_H_

#include <flutter_linux/flutter_linux.h>

// Files and pictures as the `noteduo/pasteboard` and `noteduo/drop` channels send them
// (lib/platform/pasteboard.dart, external_drop.dart): {bytes | path, extension, image, name?}.

// The files in [uris] (`file:` ones, no folders): with their [bytes], or by their path (Dart reads
// it only if it is attached).
FlValue* channel_files_from_uris(gchar** uris, bool bytes);

// The paths of the `file:` uris in [uris], folders too.
FlValue* channel_paths_from_uris(gchar** uris);

// A picture's own bytes (a PNG).
FlValue* channel_file_from_png(const guchar* data, gsize length);

#endif  // RUNNER_CHANNEL_FILES_H_

#include "channel_files.h"

#include <cstring>

namespace {

FlValue* file_at(const gchar* path, bool bytes) {
  if (!g_file_test(path, G_FILE_TEST_IS_REGULAR)) return nullptr;
  g_autofree gchar* name = g_path_get_basename(path);
  g_autofree gchar* type = g_content_type_guess(name, nullptr, 0, nullptr);
  g_autofree gchar* mime = g_content_type_get_mime_type(type);
  const gchar* dot = strrchr(name, '.');
  FlValue* file = fl_value_new_map();
  if (bytes) {
    g_autofree gchar* data = nullptr;
    gsize length = 0;
    if (!g_file_get_contents(path, &data, &length, nullptr)) {
      fl_value_unref(file);
      return nullptr;
    }
    fl_value_set_string_take(file, "bytes",
                             fl_value_new_uint8_list(reinterpret_cast<const uint8_t*>(data), length));
  } else {
    fl_value_set_string_take(file, "path", fl_value_new_string(path));
  }
  fl_value_set_string_take(
      file, "extension", fl_value_new_string(dot != nullptr && dot[1] != '\0' ? dot + 1 : "bin"));
  fl_value_set_string_take(file, "image", fl_value_new_bool(mime != nullptr && g_str_has_prefix(mime, "image/")));
  fl_value_set_string_take(file, "name", fl_value_new_string(name));
  return file;
}

}  // namespace

FlValue* channel_files_from_uris(gchar** uris, bool bytes) {
  FlValue* files = fl_value_new_list();
  for (gchar** uri = uris; uri != nullptr && *uri != nullptr; uri++) {
    g_autofree gchar* path = g_filename_from_uri(*uri, nullptr, nullptr);
    if (path == nullptr) continue;
    if (FlValue* file = file_at(path, bytes)) fl_value_append_take(files, file);
  }
  return files;
}

FlValue* channel_paths_from_uris(gchar** uris) {
  FlValue* paths = fl_value_new_list();
  for (gchar** uri = uris; uri != nullptr && *uri != nullptr; uri++) {
    g_autofree gchar* path = g_filename_from_uri(*uri, nullptr, nullptr);
    if (path != nullptr) fl_value_append_take(paths, fl_value_new_string(path));
  }
  return paths;
}

FlValue* channel_file_from_png(const guchar* data, gsize length) {
  FlValue* file = fl_value_new_map();
  fl_value_set_string_take(file, "bytes", fl_value_new_uint8_list(data, length));
  fl_value_set_string_take(file, "extension", fl_value_new_string("png"));
  fl_value_set_string_take(file, "image", fl_value_new_bool(TRUE));
  return file;
}

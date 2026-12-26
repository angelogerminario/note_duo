#include "files_channel.h"

#include <cstring>

namespace {

struct Reveal {
  FlMethodCall* call;
  GtkWindow* window;
  gchar* path;
  bool folder;
};

void respond(Reveal* reveal, gboolean went) {
  g_autoptr(FlValue) answer = fl_value_new_bool(went);
  fl_method_call_respond_success(reveal->call, answer, nullptr);
  g_object_unref(reveal->call);
  g_free(reveal->path);
  delete reveal;
}

// No file manager that selects: the folder opens in whatever opens folders.
void open_folder(Reveal* reveal) {
  g_autofree gchar* folder = reveal->folder ? g_strdup(reveal->path) : g_path_get_dirname(reveal->path);
  g_autofree gchar* uri = g_filename_to_uri(folder, nullptr, nullptr);
  respond(reveal, uri != nullptr &&
                      gtk_show_uri_on_window(reveal->window, uri, GDK_CURRENT_TIME, nullptr));
}

void shown_cb(GObject* bus, GAsyncResult* result, gpointer data) {
  auto* reveal = static_cast<Reveal*>(data);
  g_autoptr(GVariant) answer = g_dbus_connection_call_finish(G_DBUS_CONNECTION(bus), result, nullptr);
  if (answer != nullptr) {
    respond(reveal, TRUE);
  } else {
    open_folder(reveal);
  }
}

void show(Reveal* reveal) {
  g_autoptr(GDBusConnection) bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  g_autofree gchar* uri = g_filename_to_uri(reveal->path, nullptr, nullptr);
  if (bus == nullptr || uri == nullptr) {
    open_folder(reveal);
    return;
  }
  const gchar* uris[] = {uri, nullptr};
  g_dbus_connection_call(bus, "org.freedesktop.FileManager1", "/org/freedesktop/FileManager1",
                         "org.freedesktop.FileManager1", "ShowItems", g_variant_new("(^ass)", uris, ""),
                         nullptr, G_DBUS_CALL_FLAGS_NONE, 5000, nullptr, shown_cb, reveal);
}

void method_cb(FlMethodChannel*, FlMethodCall* call, gpointer window) {
  if (strcmp(fl_method_call_get_name(call), "reveal") != 0) {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  FlValue* arguments = fl_method_call_get_args(call);
  FlValue* path = fl_value_lookup_string(arguments, "path");
  FlValue* folder = fl_value_lookup_string(arguments, "folder");
  if (path == nullptr || fl_value_get_type(path) != FL_VALUE_TYPE_STRING) {
    fl_method_call_respond_error(call, "arguments", "reveal takes a path", nullptr, nullptr);
    return;
  }
  show(new Reveal{FL_METHOD_CALL(g_object_ref(call)), GTK_WINDOW(window),
                  g_strdup(fl_value_get_string(path)), folder != nullptr && fl_value_get_bool(folder)});
}

}  // namespace

void files_channel_register(GtkWindow* window, FlView* view) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel =
      fl_method_channel_new(fl_engine_get_binary_messenger(fl_view_get_engine(view)),
                            "noteduo/vault_access", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, method_cb, window, nullptr);
  g_object_set_data_full(G_OBJECT(view), "note-duo-files", channel, g_object_unref);
}

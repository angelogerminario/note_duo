#include "pasteboard.h"

#include <cstring>

#include "channel_files.h"

namespace {

struct Request {
  FlMethodCall* call;
  // `files` rather than `hasFiles`.
  bool read;
  // What the clipboard offers beside files.
  bool picture = false, text = false;
};

// Answers [request] and lets it go; takes [answer].
void respond(Request* request, FlValue* answer) {
  fl_method_call_respond_success(request->call, answer, nullptr);
  fl_value_unref(answer);
  g_object_unref(request->call);
  delete request;
}

void picture_cb(GtkClipboard*, GdkPixbuf* picture, gpointer data) {
  auto* request = static_cast<Request*>(data);
  FlValue* files = fl_value_new_list();
  if (picture != nullptr) {
    g_autofree gchar* png = nullptr;
    gsize length = 0;
    if (gdk_pixbuf_save_to_buffer(picture, &png, &length, "png", nullptr, nullptr)) {
      fl_value_append_take(files, channel_file_from_png(reinterpret_cast<const guchar*>(png), length));
    }
  }
  respond(request, files);
}

// Files first, then a picture.
void uris_cb(GtkClipboard* clipboard, gchar** uris, gpointer data) {
  auto* request = static_cast<Request*>(data);
  if (!request->read) {
    g_autoptr(FlValue) paths = channel_paths_from_uris(uris);
    const bool files = fl_value_get_length(paths) > 0;
    respond(request, fl_value_new_bool(files || (request->picture && !request->text)));
    return;
  }
  g_autoptr(FlValue) files = channel_files_from_uris(uris, true);
  if (fl_value_get_length(files) == 0 && request->picture) {
    gtk_clipboard_request_image(clipboard, picture_cb, request);
  } else {
    respond(request, fl_value_ref(files));
  }
}

void targets_cb(GtkClipboard* clipboard, GdkAtom* targets, gint count, gpointer data) {
  auto* request = static_cast<Request*>(data);
  const int n = targets == nullptr ? 0 : count;
  request->picture = n > 0 && gtk_targets_include_image(targets, n, FALSE);
  request->text = n > 0 && gtk_targets_include_text(targets, n);
  if (n > 0 && gtk_targets_include_uri(targets, n)) {
    gtk_clipboard_request_uris(clipboard, uris_cb, request);
  } else {
    uris_cb(clipboard, nullptr, request);
  }
}

void primary_cb(GtkClipboard*, const gchar* text, gpointer data) {
  g_autoptr(FlMethodCall) call = FL_METHOD_CALL(data);
  // From any app: only what Dart can take.
  const bool good = text != nullptr && g_utf8_validate(text, -1, nullptr);
  g_autoptr(FlValue) answer = good ? fl_value_new_string(text) : fl_value_new_null();
  fl_method_call_respond_success(call, answer, nullptr);
}

void method_cb(FlMethodChannel*, FlMethodCall* call, gpointer) {
  const gchar* method = fl_method_call_get_name(call);
  if (strcmp(method, "primary") == 0) {
    gtk_clipboard_request_text(gtk_clipboard_get(GDK_SELECTION_PRIMARY), primary_cb, g_object_ref(call));
    return;
  }
  if (strcmp(method, "setPrimary") == 0) {
    FlValue* text = fl_method_call_get_args(call);
    if (text != nullptr && fl_value_get_type(text) == FL_VALUE_TYPE_STRING) {
      gtk_clipboard_set_text(gtk_clipboard_get(GDK_SELECTION_PRIMARY), fl_value_get_string(text), -1);
    }
    fl_method_call_respond_success(call, nullptr, nullptr);
    return;
  }
  const bool read = strcmp(method, "files") == 0;
  if (!read && strcmp(method, "hasFiles") != 0) {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  auto* request = new Request{FL_METHOD_CALL(g_object_ref(call)), read};
  gtk_clipboard_request_targets(gtk_clipboard_get(GDK_SELECTION_CLIPBOARD), targets_cb, request);
}

}  // namespace

void pasteboard_register(FlView* view) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel =
      fl_method_channel_new(fl_engine_get_binary_messenger(fl_view_get_engine(view)),
                            "noteduo/pasteboard", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, method_cb, nullptr, nullptr);
  g_object_set_data_full(G_OBJECT(view), "note-duo-pasteboard", channel, g_object_unref);
}

#include "drop_target.h"

#include "channel_files.h"

namespace {

enum Kind : guint { kUris, kPicture, kText };

GdkAtom png() { return gdk_atom_intern_static_string("image/png"); }

FlValue* point(gint x, gint y) {
  FlValue* at = fl_value_new_map();
  fl_value_set_string_take(at, "x", fl_value_new_float(x));
  fl_value_set_string_take(at, "y", fl_value_new_float(y));
  return at;
}

void send(gpointer channel, const gchar* method, FlValue* arguments) {
  fl_method_channel_invoke_method(FL_METHOD_CHANNEL(channel), method, arguments, nullptr, nullptr, nullptr);
}

// The drag over the window now, and Dart's last answer for it: whether a drop there is taken.
struct Drag {
  GdkDragContext* context = nullptr;
  guint time = 0;
  bool taken = true;
};
Drag drag;

void tell(GdkDragContext* context, bool taken, guint time) {
  gdk_drag_status(context, taken ? GDK_ACTION_COPY : static_cast<GdkDragAction>(0), time);
}

void answered_cb(GObject* channel, GAsyncResult* result, gpointer context) {
  g_autoptr(FlMethodResponse) response =
      fl_method_channel_invoke_method_finish(FL_METHOD_CHANNEL(channel), result, nullptr);
  if (response == nullptr || context != drag.context) return;  // the drag has gone
  FlValue* answer = fl_method_response_get_result(response, nullptr);
  if (answer == nullptr || fl_value_get_type(answer) != FL_VALUE_TYPE_BOOL) return;
  const bool taken = fl_value_get_bool(answer);
  if (taken == drag.taken) return;
  drag.taken = taken;
  tell(drag.context, taken, drag.time);
}

gboolean motion_cb(GtkWidget* widget, GdkDragContext* context, gint x, gint y, guint time, gpointer channel) {
  const bool wanted = gtk_drag_dest_find_target(widget, context, nullptr) != GDK_NONE;
  if (context != drag.context) drag = {context, time, true};
  drag.time = time;
  tell(context, wanted && drag.taken, time);
  if (wanted) {
    g_autoptr(FlValue) at = point(x, y);
    fl_method_channel_invoke_method(FL_METHOD_CHANNEL(channel), "over", at, nullptr, answered_cb, context);
  }
  return TRUE;
}

void leave_cb(GtkWidget*, GdkDragContext*, guint, gpointer channel) {
  drag = {};
  send(channel, "exit", nullptr);
}

gboolean drop_cb(GtkWidget* widget, GdkDragContext* context, gint, gint, guint time, gpointer) {
  const GdkAtom target = gtk_drag_dest_find_target(widget, context, nullptr);
  if (target == GDK_NONE) return FALSE;
  gtk_drag_get_data(widget, context, target, time);
  return TRUE;
}

bool offers(GdkDragContext* context, GdkAtom target) {
  for (GList* at = gdk_drag_context_list_targets(context); at != nullptr; at = at->next) {
    if (GDK_POINTER_TO_ATOM(at->data) == target) return true;
  }
  return false;
}

void received_cb(GtkWidget* widget, GdkDragContext* context, gint x, gint y, GtkSelectionData* data,
                 guint kind, guint time, gpointer channel) {
  g_autoptr(FlValue) drop = point(x, y);
  bool any = false;
  if (kind == kUris) {
    g_auto(GStrv) uris = gtk_selection_data_get_uris(data);
    FlValue* paths = channel_paths_from_uris(uris);
    any = fl_value_get_length(paths) > 0;
    fl_value_set_string_take(drop, "paths", paths);
    fl_value_set_string_take(drop, "files", channel_files_from_uris(uris, false));
    if (!any && offers(context, png())) {
      // A picture dragged out of a web page: its address comes first, the picture is what counts.
      gtk_drag_get_data(widget, context, png(), time);
      return;
    }
    if (!any && uris != nullptr && uris[0] != nullptr) {
      g_autofree gchar* links = g_strjoinv("\n", uris);
      fl_value_set_string_take(drop, "text", fl_value_new_string(links));
      any = true;
    }
  } else if (kind == kPicture) {
    const gint length = gtk_selection_data_get_length(data);
    if (length > 0) {
      FlValue* files = fl_value_new_list();
      fl_value_append_take(files, channel_file_from_png(gtk_selection_data_get_data(data), length));
      fl_value_set_string_take(drop, "files", files);
      any = true;
    }
  } else {
    g_autofree guchar* text = gtk_selection_data_get_text(data);
    if (text != nullptr && text[0] != '\0') {
      fl_value_set_string_take(drop, "text", fl_value_new_string(reinterpret_cast<const gchar*>(text)));
      any = true;
    }
  }
  if (any) send(channel, "drop", drop);
  gtk_drag_finish(context, any, FALSE, time);
}

}  // namespace

void drop_target_register(FlView* view) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel =
      fl_method_channel_new(fl_engine_get_binary_messenger(fl_view_get_engine(view)), "noteduo/drop",
                            FL_METHOD_CODEC(codec));
  g_object_set_data_full(G_OBJECT(view), "note-duo-drop", channel, g_object_unref);

  GtkWidget* widget = GTK_WIDGET(view);
  gtk_drag_dest_set(widget, static_cast<GtkDestDefaults>(0), nullptr, 0, GDK_ACTION_COPY);
  g_autoptr(GtkTargetList) targets = gtk_target_list_new(nullptr, 0);
  gtk_target_list_add_uri_targets(targets, kUris);
  gtk_target_list_add(targets, png(), 0, kPicture);
  gtk_target_list_add_text_targets(targets, kText);
  gtk_drag_dest_set_target_list(widget, targets);
  g_signal_connect(widget, "drag-motion", G_CALLBACK(motion_cb), channel);
  g_signal_connect(widget, "drag-leave", G_CALLBACK(leave_cb), channel);
  g_signal_connect(widget, "drag-drop", G_CALLBACK(drop_cb), channel);
  g_signal_connect(widget, "drag-data-received", G_CALLBACK(received_cb), channel);
}

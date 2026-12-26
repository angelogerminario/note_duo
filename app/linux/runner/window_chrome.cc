#include "window_chrome.h"

#include <cstring>

namespace {

// As the Mac's: the first window's size, and the least that still holds a phone's layout.
constexpr int kWidth = 1100, kHeight = 760, kMinWidth = 320, kMinHeight = 400;

struct Chrome {
  GtkWindow* window = nullptr;
  FlMethodChannel* channel = nullptr;
  GtkGesture* presses = nullptr;
  // The last press, for the window manager's move: it has to follow a real one.
  GdkEvent* press = nullptr;
  bool full_screen = false;
};

struct Frame {
  int width = kWidth, height = kHeight;
  bool maximized = false;
} frame;

gchar* frame_path() {
  return g_build_filename(g_get_user_config_dir(), APPLICATION_ID, "window.ini", nullptr);
}

void pressed_cb(GtkGestureMultiPress* gesture, gint, gdouble, gdouble, gpointer data) {
  auto* self = static_cast<Chrome*>(data);
  const GdkEvent* event =
      gtk_gesture_get_last_event(GTK_GESTURE(gesture), gtk_gesture_single_get_current_sequence(
                                                           GTK_GESTURE_SINGLE(gesture)));
  if (event == nullptr) return;
  g_clear_pointer(&self->press, gdk_event_free);
  self->press = gdk_event_copy(event);
}

// The window manager takes the pointer over and Flutter never hears of the button going up: it
// is told so first.
void release_for_flutter(const GdkEvent* press) {
  g_autoptr(GdkEvent) release = gdk_event_copy(press);
  release->type = press->type == GDK_TOUCH_BEGIN ? GDK_TOUCH_END : GDK_BUTTON_RELEASE;
  gtk_main_do_event(release);
}

void drag(Chrome* self) {
  if (self->press == nullptr) return;
  guint button = 1;
  gdouble x = 0, y = 0;
  gdk_event_get_button(self->press, &button);
  gdk_event_get_root_coords(self->press, &x, &y);
  const guint32 time = gdk_event_get_time(self->press);
  release_for_flutter(self->press);
  g_clear_pointer(&self->press, gdk_event_free);
  gtk_window_begin_move_drag(self->window, button == 0 ? 1 : button, static_cast<gint>(x),
                             static_cast<gint>(y), time);
}

void toggle_maximized(GtkWindow* window) {
  if (gtk_window_is_maximized(window)) {
    gtk_window_unmaximize(window);
  } else {
    gtk_window_maximize(window);
  }
}

// What the desktop does for a double click on a title bar (its setting).
void double_click(GtkWindow* window) {
  g_autofree gchar* action = nullptr;
  g_object_get(gtk_widget_get_settings(GTK_WIDGET(window)), "gtk-titlebar-double-click", &action, nullptr);
  if (g_strcmp0(action, "none") == 0) return;
  if (g_strcmp0(action, "minimize") == 0) {
    gtk_window_iconify(window);
  } else {
    toggle_maximized(window);
  }
}

void method_cb(FlMethodChannel*, FlMethodCall* call, gpointer data) {
  auto* self = static_cast<Chrome*>(data);
  const gchar* method = fl_method_call_get_name(call);
  g_autoptr(FlValue) answer = nullptr;
  if (strcmp(method, "layout") == 0) {
    answer = fl_value_new_map();  // no buttons of its own: the app draws them
  } else if (strcmp(method, "drag") == 0) {
    drag(self);
  } else if (strcmp(method, "doubleClick") == 0) {
    double_click(self->window);
  } else if (strcmp(method, "minimize") == 0) {
    gtk_window_iconify(self->window);
  } else if (strcmp(method, "maximize") == 0) {
    toggle_maximized(self->window);
  } else if (strcmp(method, "close") == 0) {
    gtk_window_close(self->window);
  } else if (strcmp(method, "present") == 0) {
    gtk_window_present(self->window);
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  fl_method_call_respond_success(call, answer, nullptr);
}

gboolean state_cb(GtkWidget*, GdkEventWindowState* event, gpointer data) {
  auto* self = static_cast<Chrome*>(data);
  frame.maximized = (event->new_window_state & GDK_WINDOW_STATE_MAXIMIZED) != 0;
  const bool full = (event->new_window_state & GDK_WINDOW_STATE_FULLSCREEN) != 0;
  if (full != self->full_screen) {
    self->full_screen = full;
    g_autoptr(FlValue) on = fl_value_new_bool(full);
    fl_method_channel_invoke_method(self->channel, "fullScreen", on, nullptr, nullptr, nullptr);
  }
  return FALSE;
}

gboolean configure_cb(GtkWidget* widget, GdkEventConfigure*, gpointer) {
  auto* window = GTK_WINDOW(widget);
  GdkWindow* surface = gtk_widget_get_window(widget);
  if (surface == nullptr) return FALSE;
  constexpr int kNotItsOwnSize = GDK_WINDOW_STATE_MAXIMIZED | GDK_WINDOW_STATE_FULLSCREEN |
                                 GDK_WINDOW_STATE_TILED | GDK_WINDOW_STATE_ICONIFIED;
  if ((gdk_window_get_state(surface) & kNotItsOwnSize) == 0) {
    gtk_window_get_size(window, &frame.width, &frame.height);
  }
  return FALSE;
}

void free_chrome(gpointer data) {
  auto* self = static_cast<Chrome*>(data);
  g_clear_pointer(&self->press, gdk_event_free);
  g_clear_object(&self->presses);
  g_clear_object(&self->channel);
  delete self;
}

}  // namespace

void window_chrome_hide_title_bar(GtkWindow* window) {
  GtkWidget* none = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
  gtk_window_set_titlebar(window, none);
}

void window_chrome_restore(GtkWindow* window) {
  g_autofree gchar* path = frame_path();
  g_autoptr(GKeyFile) file = g_key_file_new();
  if (g_key_file_load_from_file(file, path, G_KEY_FILE_NONE, nullptr)) {
    const int width = g_key_file_get_integer(file, "window", "width", nullptr);
    const int height = g_key_file_get_integer(file, "window", "height", nullptr);
    if (width >= kMinWidth && height >= kMinHeight) {
      frame.width = width;
      frame.height = height;
    }
    frame.maximized = g_key_file_get_boolean(file, "window", "maximized", nullptr);
  }
  gtk_window_set_default_size(window, frame.width, frame.height);
  if (frame.maximized) gtk_window_maximize(window);
}

void window_chrome_save() {
  g_autofree gchar* path = frame_path();
  g_autofree gchar* folder = g_path_get_dirname(path);
  if (g_mkdir_with_parents(folder, 0700) != 0) return;
  g_autoptr(GKeyFile) file = g_key_file_new();
  g_key_file_set_integer(file, "window", "width", frame.width);
  g_key_file_set_integer(file, "window", "height", frame.height);
  g_key_file_set_boolean(file, "window", "maximized", frame.maximized);
  g_key_file_save_to_file(file, path, nullptr);
}

void window_chrome_register(GtkWindow* window, FlView* view) {
  auto* self = new Chrome();
  self->window = window;
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->channel = fl_method_channel_new(fl_engine_get_binary_messenger(fl_view_get_engine(view)),
                                        "noteduo/window", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->channel, method_cb, self, nullptr);

  // Every press in the window, before Flutter's view takes it.
  self->presses = gtk_gesture_multi_press_new(GTK_WIDGET(window));
  gtk_gesture_single_set_button(GTK_GESTURE_SINGLE(self->presses), GDK_BUTTON_PRIMARY);
  gtk_event_controller_set_propagation_phase(GTK_EVENT_CONTROLLER(self->presses), GTK_PHASE_CAPTURE);
  g_signal_connect(self->presses, "pressed", G_CALLBACK(pressed_cb), self);

  gtk_widget_set_size_request(GTK_WIDGET(view), kMinWidth, kMinHeight);
  g_signal_connect(window, "window-state-event", G_CALLBACK(state_cb), self);
  g_signal_connect(window, "configure-event", G_CALLBACK(configure_cb), nullptr);
  g_object_set_data_full(G_OBJECT(window), "note-duo-chrome", self, free_chrome);
}

#ifndef RUNNER_WINDOW_CHROME_H_
#define RUNNER_WINDOW_CHROME_H_

#include <flutter_linux/flutter_linux.h>

// The window without a title bar: the app's top band is it (lib/platform/window_chrome.dart).
// Call before the window is realized: GTK then draws its frame itself (its shadow and the
// edges that resize it) around the app.
void window_chrome_hide_title_bar(GtkWindow* window);

// Answers `noteduo/window`: layout, drag, doubleClick, minimize, maximize, close, present; tells
// `fullScreen` when the window enters or leaves it. The window owns all of it.
void window_chrome_register(GtkWindow* window, FlView* view);

// The window's size of last time, or the first one's; kept as it changes and written by
// window_chrome_save when the app quits.
void window_chrome_restore(GtkWindow* window);
void window_chrome_save();

#endif  // RUNNER_WINDOW_CHROME_H_

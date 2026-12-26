#ifndef RUNNER_CLOSING_H_
#define RUNNER_CLOSING_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

#include <memory>

// The window doesn't close before the app has written what was typed last
// (lib/shell/workspace_screen.dart's `onExitRequested`).
//
// Flutter's engine asks the app too, but only while no other window of the process is open (a
// web page's or a plugin's counts), and not at all when Windows signs out or shuts down.
class Closing {
 public:
  Closing(HWND window, flutter::BinaryMessenger* messenger);
  ~Closing();

  // The window's messages, before Flutter's own handling. Whether this one is dealt with.
  bool Handle(UINT message, WPARAM wparam);

 private:
  // Asks the app, once at a time.
  void Ask();

  // Windows is ending the session: the app is waited for here, as the process ends right after.
  void WaitForAnswer();

  struct Question {
    bool asked = false;
    bool may_close = false;
  };

  HWND window_;
  flutter::BinaryMessenger* messenger_;
  // Shared with the reply, which may come when this is gone.
  std::shared_ptr<Question> question_ = std::make_shared<Question>();
};

#endif  // RUNNER_CLOSING_H_

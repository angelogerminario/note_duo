#include "closing.h"

#include <string>
#include <string_view>

namespace {

// Longer than the app's own limit (`saveBeforeExit` in lib/shell/workspace_screen.dart, 5 s): only
// an app that hangs is closed without its answer.
constexpr UINT kPatience = 6000;

// Windows ends a process about 5 s after telling it.
constexpr ULONGLONG kSessionPatience = 4500;

constexpr UINT_PTR kTimer = 0x4E44;

// The question the engine asks when it asks (engine: platform_handler.cc).
constexpr std::string_view kQuestion =
    R"({"method":"System.requestAppExit","args":{"type":"cancelable"}})";

}  // namespace

Closing::Closing(HWND window, flutter::BinaryMessenger* messenger)
    : window_(window), messenger_(messenger) {}

Closing::~Closing() { ::KillTimer(window_, kTimer); }

bool Closing::Handle(UINT message, WPARAM wparam) {
  switch (message) {
    case WM_CLOSE:
      if (question_->may_close) {
        // Not on to the engine, which would ask again.
        ::DestroyWindow(window_);
        return true;
      }
      Ask();
      return true;
    case WM_TIMER:
      if (wparam != kTimer) return false;
      ::KillTimer(window_, kTimer);
      if (question_->asked) ::DestroyWindow(window_);
      return true;
    case WM_ENDSESSION:
      if (wparam) WaitForAnswer();
      return false;
    default:
      return false;
  }
}

void Closing::Ask() {
  if (question_->asked) return;
  *question_ = {true, false};
  ::SetTimer(window_, kTimer, kPatience, nullptr);
  messenger_->Send(
      "flutter/platform", reinterpret_cast<const uint8_t*>(kQuestion.data()), kQuestion.size(),
      [question = question_, window = window_](const uint8_t* reply, size_t size) {
        // [{"response":"exit"}] or [{"response":"cancel"}]; nothing from an app that isn't up yet.
        const std::string_view answer(reinterpret_cast<const char*>(reply), reply == nullptr ? 0 : size);
        const bool stay = answer.find("\"cancel\"") != std::string_view::npos;
        *question = {false, !stay};
        ::KillTimer(window, kTimer);
        // Later, from the window's own messages: this runs inside Flutter's.
        if (!stay) ::PostMessageW(window, WM_CLOSE, 0, 0);
      });
}

void Closing::WaitForAnswer() {
  Ask();
  const ULONGLONG end = ::GetTickCount64() + kSessionPatience;
  while (question_->asked) {
    const ULONGLONG now = ::GetTickCount64();
    if (now >= end) return;
    ::MsgWaitForMultipleObjectsEx(0, nullptr, static_cast<DWORD>(end - now), QS_ALLINPUT,
                                  MWMO_INPUTAVAILABLE);
    MSG message;
    while (question_->asked && ::PeekMessageW(&message, nullptr, 0, 0, PM_REMOVE)) {
      ::TranslateMessage(&message);
      ::DispatchMessageW(&message);
    }
  }
}

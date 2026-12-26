#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <shobjidl.h>
#include <windows.h>

#include "app_channels.h"
#include "flutter_window.h"
#include "utils.h"

namespace {

// The app's name for Windows: its taskbar button and its notifications go by it
// (lib/platform/notifications.dart has the same).
constexpr const wchar_t kAppId[] = L"AngeloGerminario.NoteDuo";

// Whether another Note Duo runs already: then its window comes to the front and this one ends (two
// would write over each other in the same vault).
bool AnotherIsRunning() {
  // Never closed: held until the process ends.
  const HANDLE running = ::CreateMutexW(nullptr, FALSE, L"Local\\AngeloGerminario.NoteDuo");
  const DWORD error = ::GetLastError();
  if (running == nullptr || error != ERROR_ALREADY_EXISTS) return false;
  if (HWND window = ::FindWindowW(Win32Window::kClassName, nullptr)) PresentWindow(window);
  return true;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  if (AnotherIsRunning()) return EXIT_SUCCESS;
  ::SetCurrentProcessExplicitAppUserModelID(kAppId);

  // Initialize COM with OLE's drag and drop, so that it is available for use in the library
  // and/or plugins.
  if (FAILED(::OleInitialize(nullptr))) return EXIT_FAILURE;

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1100, 760);
  if (!window.Create(L"Note Duo", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::OleUninitialize();
  return EXIT_SUCCESS;
}

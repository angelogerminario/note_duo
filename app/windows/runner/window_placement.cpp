#include "window_placement.h"

namespace {

constexpr const wchar_t kKey[] = L"Software\\Angelo Germinario\\Note Duo";
constexpr const wchar_t kValue[] = L"Window";

}  // namespace

void SaveWindowPlacement(HWND window) {
  WINDOWPLACEMENT placement{};
  placement.length = sizeof(placement);
  if (!::GetWindowPlacement(window, &placement)) return;
  ::RegSetKeyValueW(HKEY_CURRENT_USER, kKey, kValue, REG_BINARY, &placement, sizeof(placement));
}

void ShowWindowWhereItWas(HWND window) {
  WINDOWPLACEMENT placement{};
  DWORD size = sizeof(placement);
  const LSTATUS read =
      ::RegGetValueW(HKEY_CURRENT_USER, kKey, kValue, RRF_RT_REG_BINARY, nullptr, &placement, &size);
  if (read != ERROR_SUCCESS || size != sizeof(placement) || placement.length != sizeof(placement)) {
    ::ShowWindow(window, SW_SHOWNORMAL);
    return;
  }
  // Closed while minimized: back as it was before that. Windows moves a place no screen shows any
  // more onto one that does.
  const bool maximized = placement.showCmd == SW_SHOWMAXIMIZED ||
                         (placement.showCmd == SW_SHOWMINIMIZED && (placement.flags & WPF_RESTORETOMAXIMIZED));
  placement.showCmd = maximized ? SW_SHOWMAXIMIZED : SW_SHOWNORMAL;
  ::SetWindowPlacement(window, &placement);
}

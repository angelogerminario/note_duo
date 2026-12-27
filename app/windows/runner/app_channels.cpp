#include "app_channels.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <shlobj.h>

#include <algorithm>
#include <string>

#include "clipboard_files.h"
#include "utils.h"
#include "win32_window.h"

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;
using Call = flutter::MethodCall<EncodableValue>;
using Result = std::unique_ptr<flutter::MethodResult<EncodableValue>>;

// The file or folder at |path|, or null; to be freed. The shell takes `\` only.
PIDLIST_ABSOLUTE ItemAt(std::wstring path) {
  std::replace(path.begin(), path.end(), L'/', L'\\');
  while (path.size() > 3 && path.back() == L'\\') path.pop_back();  // a folder, but not `C:\`
  PIDLIST_ABSOLUTE item = nullptr;
  if (FAILED(::SHParseDisplayName(path.c_str(), nullptr, &item, 0, nullptr))) return nullptr;
  return item;
}

// Explorer, open on the folder |path| is in, with it selected.
bool Reveal(const std::wstring& path) {
  PIDLIST_ABSOLUTE item = ItemAt(path);
  if (item == nullptr) return false;
  const HRESULT shown = ::SHOpenFolderAndSelectItems(item, 0, nullptr, 0);
  ::CoTaskMemFree(item);
  return SUCCEEDED(shown);
}

// The file at |path| in its own app; Windows asks which when none is set. The item itself, not its
// name: a name is guessed at (`LICENSE` would run a LICENSE.exe beside it).
bool Open(HWND window, const std::wstring& path) {
  PIDLIST_ABSOLUTE item = ItemAt(path);
  if (item == nullptr) return false;
  SHELLEXECUTEINFOW run{};
  run.cbSize = sizeof(run);
  run.fMask = SEE_MASK_IDLIST | SEE_MASK_NOASYNC;
  run.hwnd = window;
  run.lpIDList = item;
  run.nShow = SW_SHOWNORMAL;
  const bool opened = ::ShellExecuteExW(&run) != FALSE;
  ::CoTaskMemFree(item);
  return opened;
}

void OnWindowCall(HWND window, const Call& call, Result result) {
  if (call.method_name() == "present") {
    PresentWindow(window);
    result->Success();
  } else if (call.method_name() == "dark") {
    const bool* dark = std::get_if<bool>(call.arguments());
    Win32Window::SetDark(window, dark != nullptr && *dark);
    result->Success();
  } else if (call.method_name() == "close") {
    ::PostMessageW(window, WM_CLOSE, 0, 0);  // as its own button does: the notes are written first
    result->Success();
  } else if (call.method_name() == "layout") {
    result->Success();  // nothing: the window keeps its title bar
  } else {
    result->NotImplemented();
  }
}

void OnPasteboardCall(HWND window, const Call& call, Result result) {
  if (call.method_name() == "hasFiles") {
    result->Success(EncodableValue(ClipboardHasFiles()));
  } else if (call.method_name() == "files") {
    result->Success(EncodableValue(ClipboardFiles(window)));
  } else {
    result->NotImplemented();
  }
}

void OnFilesCall(HWND window, const Call& call, Result result) {
  const bool open = call.method_name() == "open";
  if (!open && call.method_name() != "reveal") {
    result->NotImplemented();
    return;
  }
  const auto* arguments = std::get_if<EncodableMap>(call.arguments());
  if (arguments != nullptr) {
    const auto at = arguments->find(EncodableValue("path"));
    if (at != arguments->end()) {
      if (const auto* path = std::get_if<std::string>(&at->second)) {
        const std::wstring file = Utf16FromUtf8(*path);
        result->Success(EncodableValue(open ? Open(window, file) : Reveal(file)));
        return;
      }
    }
  }
  result->Error("arguments", "a path is missing");
}

}  // namespace

AppChannels::AppChannels(HWND window, flutter::BinaryMessenger* messenger) {
  const auto add = [&](const char* name, flutter::MethodCallHandler<EncodableValue> handler) {
    auto channel = std::make_unique<flutter::MethodChannel<EncodableValue>>(
        messenger, name, &flutter::StandardMethodCodec::GetInstance());
    channel->SetMethodCallHandler(std::move(handler));
    channels_.push_back(std::move(channel));
  };
  add("noteduo/window", [window](const Call& call, Result result) {
    OnWindowCall(window, call, std::move(result));
  });
  add("noteduo/pasteboard", [window](const Call& call, Result result) {
    OnPasteboardCall(window, call, std::move(result));
  });
  add("noteduo/vault_access",
      [window](const Call& call, Result result) { OnFilesCall(window, call, std::move(result)); });
}

void PresentWindow(HWND window) {
  if (::IsIconic(window)) ::ShowWindow(window, SW_RESTORE);
  ::SetForegroundWindow(window);
}

#include "drop_target.h"

#include <flutter/method_result_functions.h>
#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>
#include <shellapi.h>

#include <string>
#include <vector>

#include "channel_files.h"
#include "utils.h"

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;

FORMATETC Format(CLIPFORMAT format) { return {format, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL}; }

bool Offers(IDataObject* data, CLIPFORMAT format) {
  FORMATETC wanted = Format(format);
  return data->QueryGetData(&wanted) == S_OK;
}

// What the drag is told: a copy, or a link where the other app allows nothing else. Never a move:
// it would delete its file.
DWORD Taken(bool wanted, DWORD allowed) {
  if (!wanted) return DROPEFFECT_NONE;
  return allowed & DROPEFFECT_COPY ? DROPEFFECT_COPY : allowed & DROPEFFECT_LINK;
}

std::vector<std::wstring> FilesIn(IDataObject* data) {
  FORMATETC format = Format(CF_HDROP);
  STGMEDIUM medium{};
  if (FAILED(data->GetData(&format, &medium))) return {};
  std::vector<std::wstring> paths = PathsIn(static_cast<HDROP>(medium.hGlobal));
  ::ReleaseStgMedium(&medium);
  return paths;
}

// How many of |paths| are files and how many folders.
EncodableMap Counts(const std::vector<std::wstring>& paths) {
  int folders = 0;
  for (const std::wstring& path : paths) {
    const DWORD attributes = ::GetFileAttributesW(path.c_str());
    if (attributes != INVALID_FILE_ATTRIBUTES && (attributes & FILE_ATTRIBUTE_DIRECTORY)) ++folders;
  }
  return {{EncodableValue("files"), EncodableValue(static_cast<int>(paths.size()) - folders)},
          {EncodableValue("folders"), EncodableValue(folders)}};
}

std::string TextIn(IDataObject* data) {
  FORMATETC format = Format(CF_UNICODETEXT);
  STGMEDIUM medium{};
  if (FAILED(data->GetData(&format, &medium))) return {};
  std::string text;
  if (const void* memory = ::GlobalLock(medium.hGlobal)) {
    text = Utf8FromUtf16(static_cast<const wchar_t*>(memory));
    ::GlobalUnlock(medium.hGlobal);
  }
  ::ReleaseStgMedium(&medium);
  return text;
}

}  // namespace

DropTarget::DropTarget(HWND view, flutter::BinaryMessenger* messenger)
    : view_(view),
      channel_(std::make_unique<flutter::MethodChannel<EncodableValue>>(
          messenger, "noteduo/drop", &flutter::StandardMethodCodec::GetInstance())) {}

DropTarget* DropTarget::Register(HWND view, flutter::BinaryMessenger* messenger) {
  auto* target = new DropTarget(view, messenger);
  if (FAILED(::RegisterDragDrop(view, target))) {
    target->Release();
    return nullptr;
  }
  return target;
}

void DropTarget::Remove() {
  ::RevokeDragDrop(view_);
  channel_ = nullptr;
}

HRESULT DropTarget::QueryInterface(REFIID id, void** object) {
  if (id == IID_IUnknown || id == IID_IDropTarget) {
    *object = static_cast<IDropTarget*>(this);
    AddRef();
    return S_OK;
  }
  *object = nullptr;
  return E_NOINTERFACE;
}

ULONG DropTarget::AddRef() { return ++references_; }

ULONG DropTarget::Release() {
  const ULONG left = --references_;
  if (left == 0) delete this;
  return left;
}

EncodableMap DropTarget::PointIn(POINTL point) const {
  POINT at{point.x, point.y};
  ::ScreenToClient(view_, &at);
  const double scale = FlutterDesktopGetDpiForHWND(view_) / 96.0;
  return {{EncodableValue("x"), EncodableValue(at.x / scale)},
          {EncodableValue("y"), EncodableValue(at.y / scale)}};
}

void DropTarget::Send(const char* method, EncodableMap arguments) {
  if (channel_) channel_->InvokeMethod(method, std::make_unique<EncodableValue>(std::move(arguments)));
}

HRESULT DropTarget::DragEnter(IDataObject* data, DWORD keys, POINTL point, DWORD* effect) {
  const bool files = Offers(data, CF_HDROP);
  wanted_ = files || Offers(data, CF_UNICODETEXT);
  taken_ = std::make_shared<bool>(true);
  carried_ = files ? Counts(FilesIn(data)) : EncodableMap{{EncodableValue("text"), EncodableValue(true)}};
  return DragOver(keys, point, effect);
}

HRESULT DropTarget::DragOver(DWORD, POINTL point, DWORD* effect) {
  if (wanted_ && channel_) {
    EncodableMap over = PointIn(point);
    over.insert(carried_.begin(), carried_.end());
    channel_->InvokeMethod("over", std::make_unique<EncodableValue>(std::move(over)),
                           std::make_unique<flutter::MethodResultFunctions<EncodableValue>>(
                               [taken = taken_](const EncodableValue* answer) {
                                 if (answer && std::holds_alternative<bool>(*answer)) *taken = std::get<bool>(*answer);
                               },
                               nullptr, nullptr));
  }
  *effect = Taken(wanted_ && *taken_, *effect);
  return S_OK;
}

HRESULT DropTarget::DragLeave() {
  Send("exit", {});
  return S_OK;
}

HRESULT DropTarget::Drop(IDataObject* data, DWORD, POINTL point, DWORD* effect) {
  EncodableMap drop = PointIn(point);
  const std::vector<std::wstring> paths = FilesIn(data);
  if (!paths.empty()) {
    drop[EncodableValue("files")] = EncodableValue(ChannelFiles(paths, false));
    drop[EncodableValue("paths")] = EncodableValue(ChannelPaths(paths));
  } else if (std::string text = TextIn(data); !text.empty()) {
    drop[EncodableValue("text")] = EncodableValue(std::move(text));
  } else {
    *effect = DROPEFFECT_NONE;
    return DragLeave();
  }
  *effect = Taken(true, *effect);
  Send("drop", std::move(drop));
  return S_OK;
}

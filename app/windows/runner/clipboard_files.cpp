#include "clipboard_files.h"

#include <objbase.h>
#include <wincodec.h>
#include <wrl/client.h>

#include <cstring>
#include <vector>

#include "channel_files.h"

namespace {

using Microsoft::WRL::ComPtr;

// Browsers and drawing apps put a PNG there beside Windows' own picture.
UINT PngFormat() {
  static const UINT format = ::RegisterClipboardFormatW(L"PNG");
  return format;
}

bool HasPicture() {
  return ::IsClipboardFormatAvailable(PngFormat()) || ::IsClipboardFormatAvailable(CF_BITMAP);
}

std::vector<uint8_t> BytesOf(HGLOBAL memory) {
  std::vector<uint8_t> bytes;
  if (memory == nullptr) return bytes;
  if (const void* data = ::GlobalLock(memory)) {
    bytes.resize(::GlobalSize(memory));
    std::memcpy(bytes.data(), data, bytes.size());
    ::GlobalUnlock(memory);
  }
  return bytes;
}

// Windows' own picture as a PNG; empty when it can't be read.
std::vector<uint8_t> PngOf(HBITMAP bitmap) {
  ComPtr<IWICImagingFactory> factory;
  ComPtr<IWICBitmap> picture;
  ComPtr<IStream> stream;
  ComPtr<IWICBitmapEncoder> encoder;
  ComPtr<IWICBitmapFrameEncode> frame;
  if (bitmap == nullptr ||
      FAILED(::CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&factory))) ||
      FAILED(factory->CreateBitmapFromHBITMAP(bitmap, nullptr, WICBitmapIgnoreAlpha, &picture)) ||
      FAILED(::CreateStreamOnHGlobal(nullptr, TRUE, &stream)) ||
      FAILED(factory->CreateEncoder(GUID_ContainerFormatPng, nullptr, &encoder)) ||
      FAILED(encoder->Initialize(stream.Get(), WICBitmapEncoderNoCache)) ||
      FAILED(encoder->CreateNewFrame(&frame, nullptr)) || FAILED(frame->Initialize(nullptr)) ||
      FAILED(frame->WriteSource(picture.Get(), nullptr)) || FAILED(frame->Commit()) ||
      FAILED(encoder->Commit())) {
    return {};
  }
  STATSTG info{};
  HGLOBAL memory = nullptr;
  if (FAILED(stream->Stat(&info, STATFLAG_NONAME)) || FAILED(::GetHGlobalFromStream(stream.Get(), &memory))) {
    return {};
  }
  std::vector<uint8_t> png = BytesOf(memory);
  // The memory is rounded up; the stream knows its length.
  if (info.cbSize.QuadPart < png.size()) png.resize(static_cast<size_t>(info.cbSize.QuadPart));
  return png;
}

// Another app may be holding the clipboard for a moment.
bool OpenClipboardSoon(HWND owner) {
  for (int tries = 0; tries < 10; tries++) {
    if (::OpenClipboard(owner)) return true;
    ::Sleep(10);
  }
  return false;
}

}  // namespace

bool ClipboardHasFiles() {
  if (::IsClipboardFormatAvailable(CF_HDROP)) return true;
  return HasPicture() && !::IsClipboardFormatAvailable(CF_UNICODETEXT);
}

flutter::EncodableList ClipboardFiles(HWND owner) {
  if (!OpenClipboardSoon(owner)) return {};
  std::vector<std::wstring> paths;
  std::vector<uint8_t> png;
  if (HANDLE drop = ::GetClipboardData(CF_HDROP)) paths = PathsIn(static_cast<HDROP>(drop));
  if (paths.empty()) {
    png = BytesOf(::GetClipboardData(PngFormat()));
    if (png.empty()) png = PngOf(static_cast<HBITMAP>(::GetClipboardData(CF_BITMAP)));
  }
  ::CloseClipboard();

  // The files are read with the clipboard closed: other apps wait for it.
  flutter::EncodableList files = ChannelFiles(paths, true);
  if (files.empty() && !png.empty()) files.push_back(ChannelPicture(std::move(png)));
  return files;
}

#include "channel_files.h"

#include <shellapi.h>

#include <algorithm>
#include <cwctype>
#include <filesystem>
#include <fstream>
#include <iterator>
#include <optional>

#include "utils.h"

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

bool IsPicture(std::wstring extension) {
  static const wchar_t* const kPictures[] = {L"png",  L"jpg",  L"jpeg", L"gif", L"bmp", L"webp",
                                             L"svg",  L"avif", L"heic", L"tif", L"tiff"};
  std::transform(extension.begin(), extension.end(), extension.begin(),
                 [](wchar_t c) { return static_cast<wchar_t>(std::towlower(c)); });
  return std::any_of(std::begin(kPictures), std::end(kPictures),
                     [&](const wchar_t* picture) { return extension == picture; });
}

std::optional<std::vector<uint8_t>> Read(const std::filesystem::path& path) {
  std::ifstream file(path, std::ios::binary);
  if (!file) return std::nullopt;
  return std::vector<uint8_t>(std::istreambuf_iterator<char>(file), std::istreambuf_iterator<char>());
}

}  // namespace

std::vector<std::wstring> PathsIn(HDROP drop) {
  std::vector<std::wstring> paths;
  const UINT count = ::DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
  for (UINT i = 0; i < count; i++) {
    std::wstring path(::DragQueryFileW(drop, i, nullptr, 0) + 1, L'\0');
    path.resize(::DragQueryFileW(drop, i, path.data(), static_cast<UINT>(path.size())));
    paths.push_back(std::move(path));
  }
  return paths;
}

EncodableList ChannelFiles(const std::vector<std::wstring>& paths, bool bytes) {
  EncodableList files;
  for (const std::wstring& path : paths) {
    std::error_code error;
    const std::filesystem::path at(path);
    if (!std::filesystem::is_regular_file(at, error)) continue;
    std::wstring extension = at.extension().wstring();
    if (!extension.empty()) extension.erase(0, 1);
    EncodableMap file{
        {EncodableValue("extension"),
         EncodableValue(extension.empty() ? "bin" : Utf8FromUtf16(extension.c_str()))},
        {EncodableValue("image"), EncodableValue(IsPicture(extension))},
        {EncodableValue("name"), EncodableValue(Utf8FromUtf16(at.filename().wstring().c_str()))},
    };
    if (bytes) {
      std::optional<std::vector<uint8_t>> data = Read(at);
      if (!data) continue;
      file[EncodableValue("bytes")] = EncodableValue(std::move(*data));
    } else {
      file[EncodableValue("path")] = EncodableValue(Utf8FromUtf16(path.c_str()));
    }
    files.push_back(EncodableValue(std::move(file)));
  }
  return files;
}

EncodableList ChannelPaths(const std::vector<std::wstring>& paths) {
  EncodableList list;
  for (const std::wstring& path : paths) list.push_back(EncodableValue(Utf8FromUtf16(path.c_str())));
  return list;
}

EncodableValue ChannelPicture(std::vector<uint8_t> png) {
  return EncodableValue(EncodableMap{
      {EncodableValue("bytes"), EncodableValue(std::move(png))},
      {EncodableValue("extension"), EncodableValue("png")},
      {EncodableValue("image"), EncodableValue(true)},
  });
}

#ifndef RUNNER_DROP_TARGET_H_
#define RUNNER_DROP_TARGET_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <oleidl.h>
#include <windows.h>

#include <memory>

// `noteduo/drop` (lib/platform/external_drop.dart): files and text dragged in from other apps,
// with the point they are over: `over` {x, y, files, folders, text?}, answered with whether a drop
// there is taken, `exit`, `drop` {x, y, files, paths, text?}.
class DropTarget : public IDropTarget {
 public:
  // Takes the drops of |view|, Flutter's window; null when Windows refuses. Release it after
  // Remove.
  static DropTarget* Register(HWND view, flutter::BinaryMessenger* messenger);
  void Remove();

  DropTarget(const DropTarget&) = delete;
  DropTarget& operator=(const DropTarget&) = delete;

  // IUnknown:
  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID id, void** object) override;
  ULONG STDMETHODCALLTYPE AddRef() override;
  ULONG STDMETHODCALLTYPE Release() override;

  // IDropTarget:
  HRESULT STDMETHODCALLTYPE DragEnter(IDataObject* data, DWORD keys, POINTL point, DWORD* effect) override;
  HRESULT STDMETHODCALLTYPE DragOver(DWORD keys, POINTL point, DWORD* effect) override;
  HRESULT STDMETHODCALLTYPE DragLeave() override;
  HRESULT STDMETHODCALLTYPE Drop(IDataObject* data, DWORD keys, POINTL point, DWORD* effect) override;

 private:
  DropTarget(HWND view, flutter::BinaryMessenger* messenger);
  virtual ~DropTarget() = default;

  // |point| (the screen's pixels) in Flutter's own units.
  flutter::EncodableMap PointIn(POINTL point) const;
  void Send(const char* method, flutter::EncodableMap arguments);

  HWND view_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  ULONG references_ = 1;
  // Whether the drag over the window carries something the app takes.
  bool wanted_ = false;
  // What it carries, for `over`.
  flutter::EncodableMap carried_;
  // Dart's last answer for this drag; shared, as an answer may come after the window is gone.
  std::shared_ptr<bool> taken_ = std::make_shared<bool>(true);
};

#endif  // RUNNER_DROP_TARGET_H_

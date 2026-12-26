import Flutter
import UIKit

/// Files other apps give Note Duo: Open in Note Duo in their share sheet (the app's document
/// types, Info.plist), `noteduo/incoming` (app/lib/platform/incoming_files.dart). Each is copied
/// into a folder of its own in the app's temporary folder, off the main thread, and waits there:
/// - `take` → `[{name, path, size, original}]`, those copied since the last time
/// - `arrived`, told to Dart when some are ready
enum IncomingFiles {
  private static var ready: [[String: Any]] = []
  private static var channel: FlutterMethodChannel?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "noteduo/incoming", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      guard call.method == "take" else { return result(FlutterMethodNotImplemented) }
      result(ready)
      ready = []
    }
    self.channel = channel
  }

  static func take(_ contexts: Set<UIOpenURLContext>) {
    let files = contexts.filter { $0.url.isFileURL }.map { ($0.url, $0.options.openInPlace) }
    guard !files.isEmpty else { return }
    DispatchQueue.global(qos: .userInitiated).async {
      let copied = files.compactMap { copy($0.0, inPlace: $0.1) }
      guard !copied.isEmpty else { return }
      DispatchQueue.main.async {
        ready += copied
        channel?.invokeMethod("arrived", arguments: nil)
      }
    }
  }

  private static func copy(_ url: URL, inPlace: Bool) -> [String: Any]? {
    let access = url.startAccessingSecurityScopedResource()
    defer { if access { url.stopAccessingSecurityScopedResource() } }
    let manager = FileManager.default
    let folder = manager.temporaryDirectory
      .appendingPathComponent("incoming", isDirectory: true)
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let target = folder.appendingPathComponent(url.lastPathComponent)
    var done = false
    // Coordinated: a file of iCloud Drive's is downloaded first.
    NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: nil) { source in
      do {
        guard try source.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { return }
        try manager.createDirectory(
          at: folder, withIntermediateDirectories: true,
          attributes: [.protectionKey: FileProtectionType.completeUnlessOpen])
        try manager.copyItem(at: source, to: target)
        done = true
      } catch {
        try? manager.removeItem(at: folder)
      }
    }
    guard done else { return nil }
    // iOS's own copy for us (Documents/Inbox), which nobody else removes.
    if !inPlace, let documents = manager.urls(for: .documentDirectory, in: .userDomainMask).first,
      url.deletingLastPathComponent().resolvingSymlinksInPath().path
        == documents.appendingPathComponent("Inbox").resolvingSymlinksInPath().path
    {
      try? manager.removeItem(at: url)
    }
    let size = (try? target.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
    var file: [String: Any] = ["name": target.lastPathComponent, "path": target.path, "size": size]
    if inPlace { file["original"] = url.path }
    return file
  }
}

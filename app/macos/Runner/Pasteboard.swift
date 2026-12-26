import Cocoa
import FlutterMacOS
import UniformTypeIdentifiers

/// The `pasteboard` channel (internal PLAN §5.5): images and files on the pasteboard, which
/// Flutter's Clipboard (text only) can't read, pasted into a note as embeds. Text wins: Dart
/// pastes the text when there is some.
///
/// `noteduo/pasteboard`:
/// - `hasFiles` → whether it holds files (copied in Finder) or an image, and no text
/// - `files` → [{bytes, extension, image, name?}]
enum Pasteboard {
  static func register(with registrar: FlutterPluginRegistrar) {
    FlutterMethodChannel(name: "noteduo/pasteboard", binaryMessenger: registrar.messenger)
      .setMethodCallHandler { call, result in
        switch call.method {
        case "hasFiles": result(hasFiles())
        case "files": result(files(NSPasteboard.general))
        default: result(FlutterMethodNotImplemented)
        }
      }
  }

  private static let imageTypes: [NSPasteboard.PasteboardType] = [.png, .tiff]

  static func hasFiles() -> Bool {
    let board = NSPasteboard.general
    let fileURLs = board.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
    if fileURLs { return true }
    if board.string(forType: .string) != nil { return false }
    return board.availableType(from: imageTypes + [.pdf]) != nil
  }

  /// The files and folders on [board] (copied or dragged from Finder).
  static func fileURLs(_ board: NSPasteboard) -> [URL] {
    board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
  }

  /// The file at [url] for Dart: `{bytes, extension, image, name}`, or `{path, …}` without
  /// [bytes] (Dart reads it only if it is attached: a drop on the terminal types its path);
  /// nil for a folder or a file that can't be read.
  static func file(_ url: URL, bytes: Bool = true) -> [String: Any]? {
    guard !url.hasDirectoryPath else { return nil }
    let type = UTType(filenameExtension: url.pathExtension)
    var file: [String: Any] = [
      "extension": url.pathExtension.isEmpty ? "bin" : url.pathExtension,
      "image": type?.conforms(to: .image) ?? false,
      "name": url.lastPathComponent,
    ]
    if bytes {
      guard let data = try? Data(contentsOf: url) else { return nil }
      file["bytes"] = FlutterStandardTypedData(bytes: data)
    } else {
      file["path"] = url.path
    }
    return file
  }

  /// The files and images on [board] (the general pasteboard, a drop's).
  static func files(_ board: NSPasteboard) -> [[String: Any]] {
    // Files copied in Finder.
    let files = fileURLs(board).compactMap { file($0) }
    if !files.isEmpty { return files }
    // An image copied from an app: PNG (a TIFF is converted).
    if let data = board.data(forType: .png) ?? board.data(forType: .tiff).flatMap(png) {
      return [["bytes": FlutterStandardTypedData(bytes: data), "extension": "png", "image": true]]
    }
    if let pdf = board.data(forType: .pdf) {
      return [["bytes": FlutterStandardTypedData(bytes: pdf), "extension": "pdf", "image": false]]
    }
    return []
  }

  private static func png(_ tiff: Data) -> Data? {
    NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
  }
}

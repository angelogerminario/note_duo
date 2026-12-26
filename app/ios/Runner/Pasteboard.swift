import Flutter
import UIKit
import UniformTypeIdentifiers

/// The `pasteboard` channel (internal PLAN §5.5): images and files on the pasteboard, which
/// Flutter's Clipboard (text only) can't read, pasted into a note as embeds. Text wins: Dart
/// pastes the text when there is some.
///
/// `noteduo/pasteboard` (main thread):
/// - `hasFiles` → whether an item is an image or a file and none is text (no paste prompt)
/// - `files` → [{bytes, extension, image, name?}] (iOS may ask the user to allow the paste)
enum Pasteboard {
  static func register(with registrar: FlutterPluginRegistrar) {
    FlutterMethodChannel(name: "noteduo/pasteboard", binaryMessenger: registrar.messenger())
      .setMethodCallHandler { call, result in
        switch call.method {
        case "hasFiles": result(hasFiles())
        case "files": files(result)
        default: result(FlutterMethodNotImplemented)
        }
      }
  }

  /// The type to read an item as: an image, a PDF, a sound or a movie, else any data that
  /// isn't text; nil for text.
  static func fileType(_ types: [UTType]) -> UTType? {
    let text = types.contains { $0.conforms(to: .text) || $0.conforms(to: .url) }
    for kind in [UTType.image, .pdf, .audio, .movie] + (text ? [] : [UTType.data]) {
      if let type = types.first(where: { $0.conforms(to: kind) }) { return type }
    }
    return nil
  }

  static func hasFiles() -> Bool {
    let board = UIPasteboard.general
    if board.hasStrings { return false }
    let items = board.types(forItemSet: nil) ?? []
    return items.contains { fileType($0.compactMap(UTType.init)) != nil }
  }

  static func files(_ result: @escaping FlutterResult) {
    load(UIPasteboard.general.itemProviders) { result($0) }
  }

  /// The images and files of [providers] (a paste, a drop), on the main thread.
  static func load(_ providers: [NSItemProvider], done: @escaping ([[String: Any]]) -> Void) {
    var found = [[String: Any]?](repeating: nil, count: providers.count)
    let group = DispatchGroup()
    for (i, provider) in providers.enumerated() {
      guard let type = fileType(provider.registeredContentTypes) else { continue }
      group.enter()
      provider.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, _ in
        DispatchQueue.main.async {
          defer { group.leave() }
          guard let data else { return }
          var file: [String: Any] = [
            "bytes": FlutterStandardTypedData(bytes: data),
            "extension": type.preferredFilenameExtension ?? "bin",
            "image": type.conforms(to: .image),
          ]
          if let name = provider.suggestedName { file["name"] = name }
          found[i] = file
        }
      }
    }
    group.notify(queue: .main) { done(found.compactMap { $0 }) }
  }
}

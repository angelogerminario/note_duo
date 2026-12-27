import Flutter
import UIKit
import UniformTypeIdentifiers

/// Drops from other apps (Files, Photos, Safari) onto the Flutter view, which Flutter doesn't
/// receive, sent to Dart on `noteduo/drop` (its messages: lib/platform/external_drop.dart). The
/// `drop` goes at once; its files are copied to a temporary folder and follow in `content`.
final class ExternalDrop: NSObject, UIDropInteractionDelegate {
  private let channel: FlutterMethodChannel

  /// Dart's last answer: whether a drop where the drag is would be taken.
  private var taken = true
  private var lastDrop = 0

  private init(channel: FlutterMethodChannel) {
    self.channel = channel
  }

  static func attach(to controller: FlutterViewController) -> ExternalDrop {
    let drop = ExternalDrop(
      channel: FlutterMethodChannel(name: "noteduo/drop", binaryMessenger: controller.binaryMessenger))
    controller.view.addInteraction(UIDropInteraction(delegate: drop))
    return drop
  }

  private func point(_ session: UIDropSession, _ interaction: UIDropInteraction) -> [String: Any] {
    let p = interaction.view.map { session.location(in: $0) } ?? .zero
    return ["x": p.x, "y": p.y]
  }

  func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool {
    session.localDragSession == nil
  }

  func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnter session: UIDropSession) {
    taken = true
  }

  func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
    let message = point(session, interaction).merging(Self.carried(session)) { at, _ in at }
    channel.invokeMethod("over", arguments: message) { [weak self] answer in
      if let self, let answer = answer as? Bool { self.taken = answer }
    }
    return UIDropProposal(operation: taken ? .copy : .forbidden)
  }

  func dropInteraction(_ interaction: UIDropInteraction, sessionDidExit session: UIDropSession) {
    channel.invokeMethod("exit", arguments: nil)
  }

  func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnd session: UIDropSession) {
    channel.invokeMethod("exit", arguments: nil)
  }

  func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) {
    var message = point(session, interaction)
    let providers = session.items.map(\.itemProvider)
    let folders = providers.filter(Self.isFolder)
    let files = providers.compactMap { provider in Self.fileType(provider).map { (provider, $0) } }
    let channel = self.channel
    if files.isEmpty, folders.isEmpty {
      guard let text = providers.first(where: { $0.canLoadObject(ofClass: NSString.self) }) else { return }
      _ = text.loadObject(ofClass: NSString.self) { string, _ in
        DispatchQueue.main.async {
          if let string = string as? String { message["text"] = string }
          channel.invokeMethod("drop", arguments: message)
        }
      }
      return
    }
    lastDrop += 1
    let id = lastDrop
    message.merge(Self.carried(session)) { at, _ in at }
    message["id"] = id
    channel.invokeMethod("drop", arguments: message)
    Self.copy(files) { files, failed in
      channel.invokeMethod(
        "content",
        arguments: [
          "id": id, "files": files, "failed": failed, "paths": folders.map { $0.suggestedName ?? "Folder" },
        ] as [String: Any])
    }
  }

  /// How many files and folders the drag carries, or that it is text.
  private static func carried(_ session: UIDropSession) -> [String: Any] {
    let providers = session.items.map(\.itemProvider)
    let folders = providers.filter(isFolder).count
    let files = providers.filter { fileType($0) != nil }.count
    return files + folders == 0 ? ["text": true] : ["files": files, "folders": folders]
  }

  private static func isFolder(_ provider: NSItemProvider) -> Bool {
    provider.registeredContentTypes.contains { $0.conforms(to: .folder) }
  }

  /// The type to copy [provider] as; nil for text, a link and a folder. A text file (.md, .csv)
  /// counts as a file: the Files app offers it to open in place, selected text isn't.
  private static func fileType(_ provider: NSItemProvider) -> UTType? {
    if isFolder(provider) { return nil }
    return Pasteboard.fileType(provider.registeredContentTypes) ?? provider.registeredContentTypesForOpenInPlace.first
  }

  /// Copies [files] to temporary folders, one each; then [done] on the main thread, with the names
  /// of those that didn't come.
  private static func copy(
    _ files: [(NSItemProvider, UTType)], done: @escaping (_ files: [[String: Any]], _ failed: [String]) -> Void
  ) {
    var found = [[String: Any]?](repeating: nil, count: files.count)
    let group = DispatchGroup()
    for (i, (provider, type)) in files.enumerated() {
      group.enter()
      _ = provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, _ in
        // The file is there only until this returns.
        let copy = url.flatMap(copied)
        DispatchQueue.main.async {
          defer { group.leave() }
          guard let copy else { return }
          var file: [String: Any] = [
            "path": copy.path, "temporary": true, "image": type.conforms(to: .image),
            "extension": copy.pathExtension.isEmpty ? type.preferredFilenameExtension ?? "bin" : copy.pathExtension,
          ]
          if let name = provider.suggestedName { file["name"] = name }
          found[i] = file
        }
      }
    }
    group.notify(queue: .main) {
      let failed = files.indices.filter { found[$0] == nil }.map { files[$0].0.suggestedName ?? "a file" }
      done(found.compactMap { $0 }, failed)
    }
  }

  private static func copied(_ url: URL) -> URL? {
    let manager = FileManager.default
    let folder = manager.temporaryDirectory.appendingPathComponent("drop-\(UUID().uuidString)", isDirectory: true)
    let to = folder.appendingPathComponent(url.lastPathComponent)
    do {
      try manager.createDirectory(at: folder, withIntermediateDirectories: true)
      try manager.copyItem(at: url, to: to)
      return to
    } catch {
      try? manager.removeItem(at: folder)
      return nil
    }
  }
}

import Cocoa
import FlutterMacOS
import UniformTypeIdentifiers

/// Drops from other apps (Finder, Photos, a browser) on the window, which Flutter doesn't receive,
/// sent to Dart on `noteduo/drop` (its messages: lib/platform/external_drop.dart). Finder's files
/// come as their paths, folders too in `paths`. Files another app only promises (Photos, Mail, a
/// browser's picture) are written to a temporary folder after the drop and follow in `content`.
final class WindowDrops {
  private let channel: FlutterMethodChannel
  private weak var window: NSWindow?

  /// What the drag over the window carries; nil: none is there.
  private var drag: [String: Any]?
  /// Dart's last answer: whether a drop where the pointer is would be taken.
  private var taken = true
  private var lastDrop = 0

  /// Where another app writes its promised files.
  private let queue = OperationQueue()

  /// A photo may have to come from iCloud first; after this long it counts as failed.
  private static let longestWait: TimeInterval = 600

  init(window: NSWindow, messenger: FlutterBinaryMessenger) {
    self.window = window
    channel = FlutterMethodChannel(name: "noteduo/drop", binaryMessenger: messenger)
    window.registerForDraggedTypes(
      NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }
        + [.fileURL, .png, .tiff, .pdf, .string, .URL])
  }

  func entered(_ sender: NSDraggingInfo) -> NSDragOperation {
    drag = nil
    taken = true
    return updated(sender)
  }

  func updated(_ sender: NSDraggingInfo) -> NSDragOperation {
    let carried = drag ?? Self.carried(sender.draggingPasteboard)
    drag = carried
    channel.invokeMethod("over", arguments: point(sender).merging(carried) { at, _ in at }) { [weak self] answer in
      if let self, let answer = answer as? Bool { self.taken = answer }
    }
    return taken ? .copy : []
  }

  /// The drag left the window, or ended.
  func gone() {
    guard drag != nil else { return }
    drag = nil
    channel.invokeMethod("exit", arguments: nil)
  }

  func dropped(_ sender: NSDraggingInfo) -> Bool {
    let board = sender.draggingPasteboard
    var message = point(sender)
    defer { drag = nil }
    let urls = Pasteboard.fileURLs(board)
    if urls.isEmpty {
      let promised = Self.promises(board)
      if !promised.isEmpty {
        lastDrop += 1
        message.merge(drag ?? Self.carried(board)) { at, _ in at }
        message["id"] = lastDrop
        channel.invokeMethod("drop", arguments: message)
        receive(promised, id: lastDrop)
        return true
      }
    }
    let files = urls.isEmpty ? Pasteboard.files(board) : urls.compactMap { Pasteboard.file($0, bytes: false) }
    message["files"] = files
    message["paths"] = urls.map(\.path)
    if files.isEmpty, urls.isEmpty, let text = Self.text(board) { message["text"] = text }
    channel.invokeMethod("drop", arguments: message)
    return true
  }

  /// The drag's point in the Flutter view, top-left origin, in points (Flutter's logical pixels).
  private func point(_ sender: NSDraggingInfo) -> [String: Any] {
    guard let view = window?.contentViewController?.view else { return ["x": 0, "y": 0] }
    let p = view.convert(sender.draggingLocation, from: nil)
    return ["x": p.x, "y": view.isFlipped ? p.y : view.bounds.height - p.y]
  }

  /// How many files and folders are on [board], or that it is text.
  private static func carried(_ board: NSPasteboard) -> [String: Any] {
    let urls = Pasteboard.fileURLs(board)
    if !urls.isEmpty {
      let folders = urls.filter(\.hasDirectoryPath).count
      return ["files": urls.count - folders, "folders": folders]
    }
    let promised = promises(board).reduce(0) { $0 + $1.fileTypes.count }
    if promised > 0 { return ["files": promised, "folders": 0] }
    if board.availableType(from: [.png, .tiff, .pdf]) != nil { return ["files": 1, "folders": 0] }
    return ["text": true]
  }

  /// The files another app will write when asked; a link's little address file isn't one, the link
  /// goes as text.
  private static func promises(_ board: NSPasteboard) -> [NSFilePromiseReceiver] {
    let all = board.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver] ?? []
    return all.filter { receiver in
      !receiver.fileTypes.isEmpty
        && !receiver.fileTypes.contains { UTType($0)?.conforms(to: .internetLocation) ?? false }
    }
  }

  private static func text(_ board: NSPasteboard) -> String? {
    board.string(forType: .string) ?? board.string(forType: .URL)
  }

  private func receive(_ promised: [NSFilePromiseReceiver], id: Int) {
    let temporary = FileManager.default.temporaryDirectory
    var files: [[String: Any]] = []
    var failed: [String] = []
    var waiting = promised.reduce(0) { $0 + $1.fileTypes.count }
    var sent = false
    let channel = self.channel
    // On the main thread, as all that touches these.
    func send() {
      guard !sent else { return }
      sent = true
      channel.invokeMethod("content", arguments: ["id": id, "files": files, "failed": failed])
    }
    for receiver in promised {
      let folder = temporary.appendingPathComponent("drop-\(UUID().uuidString)", isDirectory: true)
      try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      receiver.receivePromisedFiles(atDestination: folder, options: [:], operationQueue: queue) { url, error in
        DispatchQueue.main.async {
          if sent {
            try? FileManager.default.removeItem(at: folder)  // too late
            return
          }
          if error == nil, var file = Pasteboard.file(url, bytes: false) {
            file["temporary"] = true
            files.append(file)
          } else {
            failed.append(url.lastPathComponent)
          }
          waiting -= 1
          if waiting == 0 { send() }
        }
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + Self.longestWait) {
      if !sent, waiting > 0 { failed.append(waiting == 1 ? "a file" : "\(waiting) files") }
      send()
    }
  }
}

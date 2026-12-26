import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow, NSDraggingDestination {
  // Our own channels (internal PLAN §5.5), kept alive with the window.
  private var vaultAccess: VaultAccess?
  private var windowChrome: WindowChrome?
  private var updates: Updates?

  /// Drops from other apps (Finder, Photos…), which Flutter doesn't receive, sent to Dart on
  /// `noteduo/drop` (lib/platform/external_drop.dart routes them by point): `over` {x, y},
  /// `exit`, `drop` {x, y, files: [{bytes | path, extension, image, name?}], paths, text?}:
  /// Finder's files come as their paths (Dart reads one only to attach it), folders too in
  /// `paths` (the terminal types them).
  private var dropChannel: FlutterMethodChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    // The title bar folds into the app's top band (WindowChrome.swift); first, as it lays the
    // content under the bar, so the sizes below are the window's whole.
    windowChrome = WindowChrome.register(
      window: self, messenger: flutterViewController.registrar(forPlugin: "NoteDuoWindowChrome").messenger)
    // A first launch opens at a size for notes, centered; later ones where the window was left
    // (SwiftUI's windows do this on their own). Narrower than 320 points the layout can't fit.
    self.contentMinSize = NSSize(width: 320, height: 400)
    self.setContentSize(NSSize(width: 1100, height: 760))
    self.center()
    self.setFrameUsingName("NoteDuoMainWindow")  // the last frame, when there is one
    self.setFrameAutosaveName("NoteDuoMainWindow")

    RegisterGeneratedPlugins(registry: flutterViewController)
    vaultAccess = VaultAccess.register(with: flutterViewController.registrar(forPlugin: "NoteDuoVaultAccess"))
    updates = Updates.register(with: flutterViewController.registrar(forPlugin: "NoteDuoUpdates"))
    Pasteboard.register(with: flutterViewController.registrar(forPlugin: "NoteDuoPasteboard"))
    Handwriting.register(with: flutterViewController.registrar(forPlugin: "NoteDuoHandwriting"))
    DeviceCalendars.register(with: flutterViewController.registrar(forPlugin: "NoteDuoCalendars"))
    dropChannel = FlutterMethodChannel(
      name: "noteduo/drop", binaryMessenger: flutterViewController.registrar(forPlugin: "NoteDuoDrop").messenger)
    registerForDraggedTypes([.fileURL, .png, .tiff, .pdf, .string])

    super.awakeFromNib()
  }

  /// [sender]'s point in the Flutter view, top-left origin, in points (Flutter's logical pixels).
  private func point(_ sender: NSDraggingInfo) -> [String: Any] {
    guard let view = contentViewController?.view else { return ["x": 0, "y": 0] }
    let p = view.convert(sender.draggingLocation, from: nil)
    return ["x": p.x, "y": view.isFlipped ? p.y : view.bounds.height - p.y]
  }

  func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    draggingUpdated(sender)
  }

  func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    dropChannel?.invokeMethod("over", arguments: point(sender))
    return .copy
  }

  func draggingExited(_ sender: NSDraggingInfo?) {
    dropChannel?.invokeMethod("exit", arguments: nil)
  }

  func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    var message = point(sender)
    let board = sender.draggingPasteboard
    let urls = Pasteboard.fileURLs(board)
    let files = urls.isEmpty ? Pasteboard.files(board) : urls.compactMap { Pasteboard.file($0, bytes: false) }
    message["files"] = files
    message["paths"] = urls.map(\.path)
    if files.isEmpty, urls.isEmpty, let text = board.string(forType: .string) { message["text"] = text }
    dropChannel?.invokeMethod("drop", arguments: message)
    return true
  }
}

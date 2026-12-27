import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow, NSDraggingDestination {
  // Our own channels (internal PLAN §5.5), kept alive with the window.
  private var vaultAccess: VaultAccess?
  private var windowChrome: WindowChrome?
  private var updates: Updates?

  /// Files and text dragged in from other apps.
  private var drops: WindowDrops?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    // The title bar folds into the app's top band (WindowChrome.swift); first, as it lays the
    // content under the bar, so the sizes below are the window's whole.
    windowChrome = WindowChrome.register(
      window: self, messenger: flutterViewController.registrar(forPlugin: "NoteDuoWindowChrome").messenger)
    // A first launch opens at a size for notes, centered; later ones where the window was left.
    // Narrower than 320 points the layout can't fit.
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
    drops = WindowDrops(
      window: self, messenger: flutterViewController.registrar(forPlugin: "NoteDuoDrop").messenger)

    super.awakeFromNib()
  }

  func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { drops?.entered(sender) ?? [] }

  func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { drops?.updated(sender) ?? [] }

  func draggingExited(_ sender: NSDraggingInfo?) { drops?.gone() }

  func draggingEnded(_ sender: NSDraggingInfo) { drops?.gone() }

  func performDragOperation(_ sender: NSDraggingInfo) -> Bool { drops?.dropped(sender) ?? false }
}

import Cocoa
import FlutterMacOS

/// The window's title bar folded into the app's top band (lib/platform/window_chrome.dart,
/// internal DESIGN §9): no title, the content under the bar, the traffic lights centred on the tab
/// row, and moving and zooming left to the app on `noteduo/window`.
///
/// AppKit would move the window for any drag that starts in the bar, tabs included (it
/// decides from its own drag region, whatever view is under the mouse), so the window isn't
/// movable by itself: the app asks (`drag`) where nothing of its own takes the drag, and
/// `performDrag` still works. A double click over Flutter's view is Flutter's too
/// (`doubleClick`: the user's title-bar action from System Settings).
final class WindowChrome {
  private weak var window: NSWindow?
  private let channel: FlutterMethodChannel
  private var observers: [NSObjectProtocol] = []
  /// The band's height and the buttons' centre line, from the top (points); nil until the app asks.
  private var band: (height: CGFloat, centerY: CGFloat)?
  /// AppKit's own distance between two buttons' left edges, read before we move them.
  private var spacing: CGFloat?

  static func register(window: NSWindow, messenger: FlutterBinaryMessenger) -> WindowChrome {
    WindowChrome(window: window, messenger: messenger)
  }

  private init(window: NSWindow, messenger: FlutterBinaryMessenger) {
    self.window = window
    channel = FlutterMethodChannel(name: "noteduo/window", binaryMessenger: messenger)
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.styleMask.insert(.fullSizeContentView)
    window.isMovable = false
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result) ?? result(nil)
    }
    let center = NotificationCenter.default
    for name in [NSWindow.didResizeNotification, NSWindow.didBecomeKeyNotification,
                 NSWindow.didResignKeyNotification, NSWindow.didChangeBackingPropertiesNotification] {
      observers.append(center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
        self?.place()
      })
    }
    observers.append(center.addObserver(
      forName: NSWindow.willEnterFullScreenNotification, object: window, queue: .main
    ) { [weak self] _ in
      self?.channel.invokeMethod("fullScreen", arguments: true)
    })
    observers.append(center.addObserver(
      forName: NSWindow.didExitFullScreenNotification, object: window, queue: .main
    ) { [weak self] _ in
      self?.place()
      self?.channel.invokeMethod("fullScreen", arguments: false)
    })
  }

  deinit {
    observers.forEach(NotificationCenter.default.removeObserver)
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let window else { return result(nil) }
    switch call.method {
    case "layout":
      let args = call.arguments as? [String: Any]
      let height = (args?["height"] as? NSNumber)?.doubleValue ?? 0
      let centerY = (args?["centerY"] as? NSNumber)?.doubleValue ?? 0
      band = (CGFloat(height), CGFloat(centerY))
      place()
      if window.styleMask.contains(.fullScreen) {
        channel.invokeMethod("fullScreen", arguments: true)
      }
      let close = window.standardWindowButton(.closeButton)
      let zoom = window.standardWindowButton(.zoomButton)
      result(["start": close?.frame.minX ?? 0, "end": zoom?.frame.maxX ?? 0])
    case "drag":
      drag(window)
      result(nil)
    case "doubleClick":
      doubleClick(window)
      result(nil)
    case "minimize":
      window.miniaturize(nil)
      result(nil)
    case "maximize":
      window.zoom(nil)
      result(nil)
    case "close":
      window.performClose(nil)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// The traffic lights centred on the band's centre line, as far from the window's left as
  /// from its top; the title bar's container as tall as the band (AppKit lays it out again on
  /// resizes and focus changes, hence the observers).
  private func place() {
    guard let window, let band, !window.styleMask.contains(.fullScreen),
          let close = window.standardWindowButton(.closeButton),
          let mini = window.standardWindowButton(.miniaturizeButton),
          let zoom = window.standardWindowButton(.zoomButton),
          let bar = close.superview, let container = bar.superview else { return }
    let spacing = self.spacing ?? max(mini.frame.minX - close.frame.minX, close.frame.width)
    self.spacing = spacing
    var frame = container.frame
    frame.size.height = band.height
    frame.origin.y = window.frame.height - band.height
    container.frame = frame
    let size = close.frame.size
    let margin = (band.centerY - size.height / 2).rounded()
    let y = bar.isFlipped ? margin : band.height - margin - size.height
    for (index, button) in [close, mini, zoom].enumerated() {
      button.setFrameOrigin(NSPoint(x: margin + CGFloat(index) * spacing, y: y))
    }
  }

  /// The window follows the mouse until it's released. The press reached Flutter, which asks
  /// once it became a drag: the current event is that drag (or, late, a synthetic press where
  /// the mouse is). The drag loop takes the release, so Flutter gets one of its own: without
  /// it, its pointer would stay down and lose the next click.
  private func drag(_ window: NSWindow) {
    var event = NSApp.currentEvent
    if let current = event, current.type == .leftMouseDown || current.type == .leftMouseDragged {
      // the press or the drag itself
    } else {
      guard NSEvent.pressedMouseButtons & 1 != 0 else { return }
      event = NSEvent.mouseEvent(
        with: .leftMouseDown, location: window.mouseLocationOutsideOfEventStream, modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
        context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
    }
    guard let event else { return }
    window.performDrag(with: event)
    if let up = NSEvent.mouseEvent(
      with: .leftMouseUp, location: window.mouseLocationOutsideOfEventStream, modifierFlags: [],
      timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
      context: nil, eventNumber: 0, clickCount: 1, pressure: 0) {
      window.sendEvent(up)
    }
  }

  /// System Settings › Desktop & Dock › "Double-click a window's title bar to": zoom (also
  /// for Fill, which has no public call), minimize, or nothing.
  private func doubleClick(_ window: NSWindow) {
    switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
    case "None": return
    case "Minimize": window.miniaturize(nil)
    default: window.zoom(nil)
    }
  }
}

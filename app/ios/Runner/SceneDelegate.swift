import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  // Drops from other apps onto the Flutter view (ExternalDrop.swift), kept with the scene.
  private var externalDrop: ExternalDrop?

  override func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    if let flutter = window?.rootViewController as? FlutterViewController {
      externalDrop = ExternalDrop.attach(to: flutter)
    }
    IncomingFiles.take(connectionOptions.urlContexts)
  }

  /// Files from another app's share sheet are ours; links go on to Flutter and its plugins.
  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    IncomingFiles.take(URLContexts)
    let links = URLContexts.filter { !$0.url.isFileURL }
    if !links.isEmpty { super.scene(scene, openURLContexts: links) }
  }
}

/// The window's root (Main.storyboard): Flutter's view, choosing what iOS 27.1 puts beside the
/// camera of a folded iPhone Duo. Its clock and battery are hidden there, and on the open one held upright (internal 1273, 1826): a top bar
/// then stands beside the camera itself, its room ([CameraPlace]) told to Dart as it changes (a
/// fold, a turn, a Live Activity growing round the camera). [allowsVerticalBar] false (the default)
/// keeps the system's vertical bar's strip off the side; Dart allows it while a page is open on a
/// phone (`noteduo/vertical_bar`, app/lib/platform/vertical_bar.dart). Other devices have no such
/// camera: nothing changes there.
class RunnerViewController: FlutterViewController {
  var allowsVerticalBar = false {
    didSet {
      guard allowsVerticalBar != oldValue else { return }
      if #available(iOS 27.1, *) { setNeedsUpdateOfVerticalBarConfiguration() }
    }
  }

  /// Told each new [CameraPlace].
  var onCameraPlace: ((CameraPlace) -> Void)?
  private var lastPlace: CameraPlace?
  private var hidesIcons = false

  @available(iOS 27.1, *)
  override var preferredVerticalBarBehavior: UIVerticalBarBehavior {
    allowsVerticalBar ? .automatic : .disabled
  }

  override var prefersStatusBarHidden: Bool { hidesIcons || super.prefersStatusBarHidden }

  override func viewDidLoad() {
    super.viewDidLoad()
    guard #available(iOS 27.1, *) else { return }
    // Holds nothing: pinned to the room a top bar has, it makes the view lay out when only that
    // room changes (a Live Activity), and [viewDidLayoutSubviews] tells it.
    let sensor = UIView()
    sensor.isUserInteractionEnabled = false
    sensor.accessibilityElementsHidden = true
    sensor.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(sensor)
    let guide = view.layoutGuide(for: CameraPlace.region)
    NSLayoutConstraint.activate([
      sensor.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
      sensor.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
      sensor.topAnchor.constraint(equalTo: guide.topAnchor),
      sensor.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
    ])
    registerForTraitChanges(
      [UITraitHorizontalSizeClass.self, UITraitVerticalSizeClass.self], action: #selector(cameraMoved))
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    cameraMoved()
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    cameraMoved()
  }

  /// Where the camera is now, and the room a top bar has beside it.
  var cameraPlace: CameraPlace {
    guard #available(iOS 27.1, *) else { return .none }
    return CameraPlace(of: view)
  }

  @objc private func cameraMoved() {
    let place = cameraPlace
    // Folded, and opened upright (the one phone whose window is regular and taller than wide): there
    // iOS lays the icons in a row whatever the app asks. Opened sideways they stand beside the camera
    // and take no row.
    let folded = place.edge != 0 && traitCollection.horizontalSizeClass == .compact
    let openUpright =
      traitCollection.userInterfaceIdiom == .phone && traitCollection.horizontalSizeClass == .regular
      && view.bounds.height > view.bounds.width
    let hides = folded || openUpright
    if hides != hidesIcons {
      hidesIcons = hides
      setNeedsStatusBarAppearanceUpdate()
    }
    guard place != lastPlace else { return }
    lastPlace = place
    onCameraPlace?(place)
  }
}

/// The camera of an iPhone Duo: the edge it is by (iOS 27.1's `verticalBarEdge`: 1 the leading, 2
/// the trailing; 0 a device or a posture without one) and the room iOS gives a top bar beside it,
/// clear of it and of a Live Activity, as insets from the view's edges.
struct CameraPlace: Equatable {
  var edge = 0
  var bar = UIEdgeInsets.zero

  static let none = CameraPlace()

  /// A top bar of iOS's least button height.
  @available(iOS 27.1, *)
  static var region: UIView.LayoutRegion { .bar(onEdge: UIRectEdge.top, extent: 44) }

  /// The channel's form: the edge, then the bar's left, top, right and bottom insets.
  var message: [Double] { [Double(edge), bar.left, bar.top, bar.right, bar.bottom] }
}

extension CameraPlace {
  @available(iOS 27.1, *)
  init(of view: UIView) {
    // The scene's: a view's own says none while the vertical bar is off.
    switch view.window?.windowScene?.traitCollection.verticalBarEdge {
    case .leading: edge = 1
    case .trailing: edge = 2
    default: return
    }
    bar = view.edgeInsets(for: CameraPlace.region)
  }
}

/// The `vertical_bar` channel (main thread): `allow` (a Bool) → whether the system's vertical bar
/// may take its strip beside the page ([RunnerViewController.allowsVerticalBar]); `camera` →
/// [CameraPlace.message] now; the app is told `camera` with it as it changes.
enum VerticalBar {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "noteduo/vertical_bar", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "allow":
        guard let allowed = call.arguments as? Bool else {
          result(FlutterMethodNotImplemented)
          return
        }
        for root in roots() { root.allowsVerticalBar = allowed }
        result(nil)
      case "camera":
        let root = roots().first
        root?.onCameraPlace = { channel.invokeMethod("camera", arguments: $0.message) }
        result((root?.cameraPlace ?? .none).message)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func roots() -> [RunnerViewController] {
    UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
      .compactMap { $0.rootViewController as? RunnerViewController }
  }
}

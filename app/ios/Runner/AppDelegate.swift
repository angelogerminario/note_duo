import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  // Our own channels (internal PLAN §5.5), kept alive with the app.
  private var vaultAccess: VaultAccess?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Taps on notifications, and those that come while the app is open, reach the plugin
    // (flutter_local_notifications) through Flutter's app delegate.
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    let registry = engineBridge.pluginRegistry
    GeneratedPluginRegistrant.register(with: registry)
    if let registrar = registry.registrar(forPlugin: "NoteDuoVaultAccess") {
      vaultAccess = VaultAccess.register(with: registrar)
    }
    if let registrar = registry.registrar(forPlugin: "NoteDuoPasteboard") {
      Pasteboard.register(with: registrar)
    }
    if let registrar = registry.registrar(forPlugin: "NoteDuoBackground") {
      BackgroundTasks.register(with: registrar)
    }
    if let registrar = registry.registrar(forPlugin: "NoteDuoProtection") {
      FileProtection.register(with: registrar)
    }
    if let registrar = registry.registrar(forPlugin: "NoteDuoIncoming") {
      IncomingFiles.register(with: registrar)
    }
    if let registrar = registry.registrar(forPlugin: "NoteDuoHandwriting") {
      Handwriting.register(with: registrar)
    }
    if let registrar = registry.registrar(forPlugin: "NoteDuoCalendars") {
      DeviceCalendars.register(with: registrar)
    }
    if let registrar = registry.registrar(forPlugin: "NoteDuoVerticalBar") {
      VerticalBar.register(with: registrar)
    }
  }
}

/// The `background` channel (app/lib/platform/background_task.dart): time to finish the git
/// push after the app leaves the screen.
/// - `begin` name → a task id (ended by `end` id, or by iOS when the time runs out)
/// - `canReadFiles` → whether protected files can be read (false while the phone is locked)
enum BackgroundTasks {
  static func register(with registrar: FlutterPluginRegistrar) {
    FlutterMethodChannel(name: "noteduo/background", binaryMessenger: registrar.messenger())
      .setMethodCallHandler { call, result in
        let app = UIApplication.shared
        switch call.method {
        case "begin":
          var task = UIBackgroundTaskIdentifier.invalid
          task = app.beginBackgroundTask(withName: call.arguments as? String) {
            // Out of time: end it (the push resumes at the next sync).
            if task != .invalid { app.endBackgroundTask(task) }
            task = .invalid
          }
          result(task.rawValue)
        case "end":
          if let raw = call.arguments as? Int, raw != UIBackgroundTaskIdentifier.invalid.rawValue {
            app.endBackgroundTask(UIBackgroundTaskIdentifier(rawValue: raw))
          }
          result(nil)
        case "canReadFiles":
          result(app.isProtectedDataAvailable)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
  }
}

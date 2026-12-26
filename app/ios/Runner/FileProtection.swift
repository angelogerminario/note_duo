import Flutter
import Foundation

/// The `protection` channel (docs/formats/ENCRYPTION.md "Locked iPhones and iPads"): iOS Data Protection on an
/// encrypted vault's files and its index, which Dart can't set. With `completeUnlessOpen` a
/// file can't be opened while the phone is locked (a file already open, a save in progress,
/// finishes); new files take their folder's class. Folders a provider owns (iCloud Drive…)
/// may refuse it.
///
/// `noteduo/protection` (the work runs off the main thread):
/// - `protectFolder {path, protection}` → whether it stuck: the folder and everything in it,
///   except `.git` at its root (git needs it while the phone is locked)
/// - `protectFiles {paths, protection}`: these files, when they exist (the index, -wal, -shm)
enum FileProtection {
  static func register(with registrar: FlutterPluginRegistrar) {
    FlutterMethodChannel(name: "noteduo/protection", binaryMessenger: registrar.messenger())
      .setMethodCallHandler { call, result in
        let args = call.arguments as? [String: Any] ?? [:]
        guard let protection = (args["protection"] as? String).flatMap(type) else {
          result(FlutterError(code: "args", message: "No protection class", details: nil))
          return
        }
        switch call.method {
        case "protectFolder":
          guard let path = args["path"] as? String else { return result(FlutterError(code: "args", message: nil, details: nil)) }
          DispatchQueue.global(qos: .utility).async {
            let stuck = protectFolder(URL(fileURLWithPath: path, isDirectory: true), protection)
            DispatchQueue.main.async { result(stuck) }
          }
        case "protectFiles":
          let paths = args["paths"] as? [String] ?? []
          DispatchQueue.global(qos: .utility).async {
            for path in paths where FileManager.default.fileExists(atPath: path) {
              try? FileManager.default.setAttributes([.protectionKey: protection], ofItemAtPath: path)
            }
            DispatchQueue.main.async { result(nil) }
          }
        default: result(FlutterMethodNotImplemented)
        }
      }
  }

  static func type(_ name: String) -> FileProtectionType? {
    switch name {
    case "completeUnlessOpen": .completeUnlessOpen
    case "completeUntilFirstUserAuthentication": .completeUntilFirstUserAuthentication
    default: nil
    }
  }

  /// False when an item refused it or the folder's class didn't change (a provider's folder).
  static func protectFolder(_ root: URL, _ protection: FileProtectionType) -> Bool {
    let fm = FileManager.default
    var stuck = true
    func protect(_ url: URL) {
      do {
        try fm.setAttributes([.protectionKey: protection], ofItemAtPath: url.path)
      } catch {
        stuck = false
      }
    }
    protect(root)
    let git = root.appendingPathComponent(".git").standardizedFileURL.path
    if let items = fm.enumerator(at: root, includingPropertiesForKeys: nil) {
      for case let url as URL in items {
        if url.standardizedFileURL.path == git {
          items.skipDescendants()
          continue
        }
        protect(url)
      }
    }
    let expected: URLFileProtection = protection == .completeUnlessOpen ? .completeUnlessOpen : .completeUntilFirstUserAuthentication
    if let value = try? root.resourceValues(forKeys: [.fileProtectionKey]).fileProtection, value != expected {
      stuck = false
    }
    return stuck
  }
}

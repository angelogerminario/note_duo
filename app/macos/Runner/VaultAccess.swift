import Cocoa
import FlutterMacOS

/// The `vault_access` channel on the Mac (internal PLAN §5.5): a folder chosen in an open panel, kept
/// by a security-scoped bookmark (app scope) the Dart side stores in its vault list. Access to
/// an opened folder is held until Dart releases it; dart:io then works on it (the app ran in
/// the App Sandbox until internal 1222; bookmarks made then still open).
///
/// The system ties the scope to the app's id and a key in the keychain, and without them the bookmark
/// doesn't open. Outside the sandbox the scope isn't needed, so the bookmark is then read without it
/// (internal 2050).
///
/// `noteduo/vault_access` (main thread):
/// - `pick` → {path, name, bookmark (base64)} or nil when cancelled
/// - `open` {bookmark} → {path, token, bookmark? (fresh, when the old one was stale or its scope is lost)}
/// - `release` {token}
/// - `reveal` {path} → whether Finder shows it, selected in its folder (a folder too)
final class VaultAccess: NSObject {
  /// Folders with access started, by token.
  private var opened: [String: URL] = [:]

  static func register(with registrar: FlutterPluginRegistrar) -> VaultAccess {
    let instance = VaultAccess()
    FlutterMethodChannel(name: "noteduo/vault_access", binaryMessenger: registrar.messenger)
      .setMethodCallHandler { call, result in instance.handle(call, result) }
    return instance
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "pick": pick(result)
    case "open": result(open(bookmark: args["bookmark"] as? String ?? ""))
    case "release":
      if let url = opened.removeValue(forKey: args["token"] as? String ?? "") {
        url.stopAccessingSecurityScopedResource()
      }
      result(nil)
    case "reveal":
      let path = args["path"] as? String ?? ""
      guard !path.isEmpty, FileManager.default.fileExists(atPath: path) else { return result(false) }
      NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
      result(true)
    default: result(FlutterMethodNotImplemented)
    }
  }

  private func pick(_ result: @escaping FlutterResult) {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.allowsMultipleSelection = false
    panel.canCreateDirectories = true
    panel.message = "Choose the folder to open as a vault."
    panel.prompt = "Open"
    panel.begin { response in
      guard response == .OK, let url = panel.url else { return result(nil) }
      do {
        let bookmark = try Self.bookmark(of: url)
        result(["path": url.path, "name": url.lastPathComponent, "bookmark": bookmark.base64EncodedString()])
      } catch {
        result(FlutterError(code: "bookmark", message: error.localizedDescription, details: "\(error)"))
      }
    }
  }

  /// With the scope, or without it when the system can't make one.
  private static func bookmark(of url: URL) throws -> Data {
    do {
      return try url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
    } catch {
      return try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    }
  }

  /// The folder a bookmark leads to, and whether it needs a fresh one.
  private static func resolve(_ data: Data) throws -> (url: URL, renew: Bool) {
    var stale = false
    do {
      let url = try URL(resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil,
                        bookmarkDataIsStale: &stale)
      return (url, stale)
    } catch let error as CocoaError where error.code != .fileNoSuchFile {
      return (try URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale), true)
    }
  }

  /// Resolves the bookmark and starts access, kept until `release`.
  private func open(bookmark: String) -> Any {
    guard let data = Data(base64Encoded: bookmark) else {
      return FlutterError(code: "unavailable", message: "The folder's bookmark is damaged.", details: nil)
    }
    do {
      let (url, renew) = try Self.resolve(data)
      let token = UUID().uuidString
      if url.startAccessingSecurityScopedResource() { opened[token] = url }
      var reply: [String: Any] = ["path": url.path, "token": token]
      if renew, let fresh = try? Self.bookmark(of: url) {
        reply["bookmark"] = fresh.base64EncodedString()
      }
      return reply
    } catch {
      return FlutterError(
        code: "unavailable",
        message: "The folder can't be reached any more. If it's still there, open it again with Add Vault.",
        details: "\(error)")
    }
  }
}

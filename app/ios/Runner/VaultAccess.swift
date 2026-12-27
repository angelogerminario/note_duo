import Flutter
import UIKit
import UniformTypeIdentifiers

/// The `vault_access` channel (internal PLAN §5.5): a folder picked in Files, kept by a
/// security-scoped bookmark the Dart side stores in its vault list. Access to an opened folder is
/// held until Dart releases it (when the vault closes); dart:io then works on the folder.
/// Coordinated I/O and the file presenter come later.
///
/// `noteduo/vault_access` (main thread):
/// - `pick` → {path, name, bookmark (base64)} or nil when cancelled
/// - `open` {bookmark} → {path, token, bookmark? (fresh, when the old one was stale)}
/// - `release` {token}
/// - `reveal` {path, folder} → whether Files opened: at the folder, or at a file's folder
///   (Files can't select a file). Its undocumented `shareddocuments://` URL with the real path.
final class VaultAccess: NSObject, UIDocumentPickerDelegate {
  private let registrar: FlutterPluginRegistrar
  private var pendingPick: FlutterResult?
  /// Folders with access started, by token.
  private var opened: [String: URL] = [:]

  private init(registrar: FlutterPluginRegistrar) {
    self.registrar = registrar
  }

  static func register(with registrar: FlutterPluginRegistrar) -> VaultAccess {
    let instance = VaultAccess(registrar: registrar)
    FlutterMethodChannel(name: "noteduo/vault_access", binaryMessenger: registrar.messenger())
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
      reveal(path: args["path"] as? String ?? "", folder: args["folder"] as? Bool ?? false, result)
    default: result(FlutterMethodNotImplemented)
    }
  }

  private func pick(_ result: @escaping FlutterResult) {
    guard pendingPick == nil else {
      return result(FlutterError(code: "busy", message: "The folder picker is already open", details: nil))
    }
    guard let host = registrar.viewController ?? Self.keyWindowRoot() else {
      return result(FlutterError(code: "noView", message: "No view controller to present from", details: nil))
    }
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
    picker.delegate = self
    pendingPick = result
    host.present(picker, animated: true)
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let result = pendingPick else { return }
    pendingPick = nil
    guard let url = urls.first else { return result(nil) }
    let accessing = url.startAccessingSecurityScopedResource()
    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
    do {
      let bookmark = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
      result(["path": url.path, "name": url.lastPathComponent, "bookmark": bookmark.base64EncodedString()])
    } catch {
      result(FlutterError(code: "bookmark", message: error.localizedDescription, details: "\(error)"))
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    pendingPick?(nil)
    pendingPick = nil
  }

  /// Resolves the bookmark and starts access, kept until `release`.
  private func open(bookmark: String) -> Any {
    guard let data = Data(base64Encoded: bookmark) else {
      return FlutterError(code: "unavailable", message: "The folder's bookmark is damaged.", details: nil)
    }
    do {
      var stale = false
      let url = try URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
      let token = UUID().uuidString
      if url.startAccessingSecurityScopedResource() { opened[token] = url }
      var reply: [String: Any] = ["path": url.path, "token": token]
      if stale, let fresh = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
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

  /// Opens Files at `path` (a folder) or at a file's folder. Files wants the real path
  /// (`/private/var/…`), which `realpath` gives (`resolvingSymlinksInPath` strips `/private`).
  private func reveal(path: String, folder: Bool, _ result: @escaping FlutterResult) {
    var url = URL(fileURLWithPath: path)
    if !folder { url.deleteLastPathComponent() }
    guard let resolved = realpath(url.path, nil) else { return result(false) }
    let real = String(cString: resolved)
    free(resolved)
    guard var parts = URLComponents(url: URL(fileURLWithPath: real, isDirectory: true), resolvingAgainstBaseURL: false)
    else { return result(false) }
    parts.scheme = "shareddocuments"
    guard let files = parts.url else { return result(false) }
    UIApplication.shared.open(files) { opened in result(opened) }
  }

  private static func keyWindowRoot() -> UIViewController? {
    UIApplication.shared.connectedScenes
      .compactMap { ($0 as? UIWindowScene)?.keyWindow }
      .first?.rootViewController
  }
}

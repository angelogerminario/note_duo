import Cocoa
import FlutterMacOS
import Sparkle

/// The Mac app's updates (lib/platform/app_updates.dart, internal 1608): Sparkle checks, downloads,
/// verifies and installs; what the user sees is the app's own (Settings › About, the sidebar's row),
/// told on `noteduo/updates` as `state` {state, …}. Sparkle's own windows never show.
///
/// Off (`start` answers false) in a build without the public key the updates are signed with
/// (`SUPublicEDKey`, Info.plist): nothing could be verified.
final class Updates: NSObject, SPUUserDriver, SPUUpdaterDelegate {
  private let channel: FlutterMethodChannel
  private var updater: SPUUpdater?

  /// Sparkle's question left open: install what was found, or restart into what is ready.
  private var answer: ((SPUUserUpdateChoice) -> Void)?
  /// Stops the check or the download that runs.
  private var stop: (() -> Void)?
  /// The user asked for the update: a check that finds it goes straight on to the download.
  private var wanted = false
  private var item: SUAppcastItem?
  private var received: UInt64 = 0
  private var expected: UInt64 = 0
  private var toldPercent = -1

  static func register(with registrar: FlutterPluginRegistrar) -> Updates {
    Updates(messenger: registrar.messenger)
  }

  private init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "noteduo/updates", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result) ?? result(nil)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "start":
      result(start(automatic: call.arguments as? Bool ?? true))
    case "automatic":
      updater?.automaticallyChecksForUpdates = call.arguments as? Bool ?? true
      result(nil)
    case "check":
      wanted = false
      updater?.checkForUpdates()
      result(nil)
    case "install":
      install()
      result(nil)
    case "cancel":
      wanted = false
      stop?()
      result(nil)
    case "restart":
      reply(.install)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func start(automatic: Bool) -> Bool {
    if updater != nil { return true }
    let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? ""
    guard !key.isEmpty else { return false }
    let updater = SPUUpdater(
      hostBundle: .main, applicationBundle: .main, userDriver: self, delegate: self)
    updater.automaticallyChecksForUpdates = automatic
    do {
      try updater.start()
    } catch {
      NSLog("Updates are off: \(error.localizedDescription)")
      return false
    }
    self.updater = updater
    return true
  }

  /// What was found, downloaded; found again first when Sparkle let go of it (after a cancel).
  private func install() {
    if answer != nil {
      reply(.install)
    } else {
      wanted = true
      updater?.checkForUpdates()
    }
  }

  private func reply(_ choice: SPUUserUpdateChoice) {
    let answer = self.answer
    self.answer = nil
    answer?(choice)
  }

  private func tell(_ state: String, _ more: [String: Any] = [:]) {
    var message = more
    message["state"] = state
    if let item {
      message["version"] = item.displayVersionString
      message["build"] = item.versionString
      message["notes"] = item.itemDescription ?? ""
      message["size"] = Int(item.contentLength)
    }
    if let checked = updater?.lastUpdateCheckDate {
      message["checked"] = Int(checked.timeIntervalSince1970 * 1000)
    }
    channel.invokeMethod("state", arguments: message)
  }

  // MARK: SPUUpdaterDelegate

  /// A check of its own that found nothing tells the user driver nothing.
  func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: Error) {
    item = nil
    tell("current")
  }

  // MARK: SPUUserDriver

  func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
    // Never asked: the switch in Settings › About is the answer.
    reply(SUUpdatePermissionResponse(
      automaticUpdateChecks: updater?.automaticallyChecksForUpdates ?? true, sendSystemProfile: false))
  }

  func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
    stop = cancellation
    if !wanted { tell("checking") }
  }

  func showUpdateFound(
    with appcastItem: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void
  ) {
    item = appcastItem
    stop = nil
    answer = reply
    if wanted {
      wanted = false
      self.reply(.install)
    } else {
      tell(state.stage == .installing ? "ready" : "found")
    }
  }

  func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}

  func showUpdateReleaseNotesFailedToDownloadWithError(_ error: Error) {}

  func showUpdateNotFoundWithError(_ error: Error, acknowledgement: @escaping () -> Void) {
    wanted = false
    acknowledgement()
  }

  func showUpdaterError(_ error: Error, acknowledgement: @escaping () -> Void) {
    wanted = false
    answer = nil
    stop = nil
    // Sparkle's words say what failed; its cause (the network's, the signature's) goes in the log.
    let cause = (error as NSError).userInfo[NSUnderlyingErrorKey] as? NSError
    let offline = [error as NSError, cause].contains { $0?.domain == NSURLErrorDomain }
    tell("failed", [
      "error": [error.localizedDescription, cause?.localizedDescription].compactMap { $0 }.joined(separator: " "),
      "offline": offline,
    ])
    acknowledgement()
  }

  func showDownloadInitiated(cancellation: @escaping () -> Void) {
    stop = cancellation
    received = 0
    expected = item?.contentLength ?? 0
    toldPercent = -1
    tellDownload()
  }

  func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
    if expectedContentLength > 0 { expected = expectedContentLength }
  }

  func showDownloadDidReceiveData(ofLength length: UInt64) {
    received += length
    tellDownload()
  }

  /// Once per percent: a fast line gives thousands of pieces.
  private func tellDownload() {
    let percent = expected == 0 ? 0 : Int(min(100, received * 100 / expected))
    guard percent != toldPercent else { return }
    toldPercent = percent
    tell("loading", ["received": Int(received), "total": Int(expected)])
  }

  func showDownloadDidStartExtractingUpdate() {
    stop = nil
    tell("preparing")
  }

  func showExtractionReceivedProgress(_ progress: Double) {}

  func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
    answer = reply
    tell("ready")
  }

  func showInstallingUpdate(
    withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void
  ) {}

  func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
    acknowledgement()
  }

  /// Sparkle let go of what it was doing: after a cancelled download the update is still there.
  func dismissUpdateInstallation() {
    let cancelled = stop != nil && item != nil
    answer = nil
    stop = nil
    if cancelled { tell("found") }
  }
}

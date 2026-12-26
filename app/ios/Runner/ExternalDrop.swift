import Flutter
import UIKit

/// Drops from other apps (Files, Photos, Safari) onto the Flutter view, which Flutter doesn't
/// receive, sent to Dart on `noteduo/drop` (lib/platform/external_drop.dart routes them by point):
/// - `over` {x, y} while a drag moves over the app; `exit` when it leaves or ends
/// - `drop` {x, y, files: [{bytes, extension, image, name?}], text?}: files, else text
final class ExternalDrop: NSObject, UIDropInteractionDelegate {
  private let channel: FlutterMethodChannel

  private init(channel: FlutterMethodChannel) {
    self.channel = channel
  }

  static func attach(to controller: FlutterViewController) -> ExternalDrop {
    let drop = ExternalDrop(
      channel: FlutterMethodChannel(name: "noteduo/drop", binaryMessenger: controller.binaryMessenger))
    controller.view.addInteraction(UIDropInteraction(delegate: drop))
    return drop
  }

  private func point(_ session: UIDropSession, _ interaction: UIDropInteraction) -> [String: Any] {
    let p = interaction.view.map { session.location(in: $0) } ?? .zero
    return ["x": p.x, "y": p.y]
  }

  func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool {
    session.localDragSession == nil
  }

  func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
    channel.invokeMethod("over", arguments: point(session, interaction))
    return UIDropProposal(operation: .copy)
  }

  func dropInteraction(_ interaction: UIDropInteraction, sessionDidExit session: UIDropSession) {
    channel.invokeMethod("exit", arguments: nil)
  }

  func dropInteraction(_ interaction: UIDropInteraction, sessionDidEnd session: UIDropSession) {
    channel.invokeMethod("exit", arguments: nil)
  }

  func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) {
    var message = point(session, interaction)
    let providers = session.items.map(\.itemProvider)
    let channel = self.channel
    Pasteboard.load(providers) { files in
      message["files"] = files
      let text = providers.first { $0.canLoadObject(ofClass: NSString.self) }
      guard files.isEmpty, let text else { return channel.invokeMethod("drop", arguments: message) }
      _ = text.loadObject(ofClass: NSString.self) { string, _ in
        DispatchQueue.main.async {
          if let string = string as? String { message["text"] = string }
          channel.invokeMethod("drop", arguments: message)
        }
      }
    }
  }
}

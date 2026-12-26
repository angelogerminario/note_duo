#if os(iOS)
import Flutter
#else
import FlutterMacOS
#endif
import CoreGraphics
import Foundation
import Vision

/// The `handwriting` channel (app/lib/platform/handwriting.dart; internal 555): a drawing's pen strokes
/// drawn as ink, dark on white, and read by Apple's Vision text recognition (accurate, the language
/// found by itself), off the main thread. The same file on iOS and macOS.
///
/// `noteduo/handwriting`:
/// - `read` {strokes: [Float64List of x, y, pressure…], widths: [Double]} → the lines read,
///   top to bottom, joined by "\n" ("" when nothing was read)
/// - `languages` → the languages Vision reads, e.g. ["en-US", "it-IT", …]
enum Handwriting {
  static func register(with registrar: FlutterPluginRegistrar) {
    #if os(iOS)
    let messenger = registrar.messenger()
    #else
    let messenger = registrar.messenger
    #endif
    FlutterMethodChannel(name: "noteduo/handwriting", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        switch call.method {
        case "read":
          guard let args = call.arguments as? [String: Any],
                let list = args["strokes"] as? [FlutterStandardTypedData],
                let widths = args["widths"] as? [Double]
          else { return result(FlutterError(code: "args", message: "strokes and widths", details: nil)) }
          let strokes = list.map { data in
            data.data.withUnsafeBytes { Array($0.bindMemory(to: Double.self)) }
          }
          DispatchQueue.global(qos: .utility).async {
            let text = read(strokes, widths)
            DispatchQueue.main.async { result(text) }
          }
        case "languages":
          result((try? VNRecognizeTextRequest().supportedRecognitionLanguages()) ?? [])
        default:
          result(FlutterMethodNotImplemented)
        }
      }
  }

  /// The strokes as an image Vision reads well: 2 pixels a point (less for a big drawing, at most
  /// 4,096 pixels a side), 16 points of white around them.
  static func image(_ strokes: [[Double]], _ widths: [Double]) -> CGImage? {
    var minX = Double.infinity, minY = Double.infinity, maxX = -Double.infinity, maxY = -Double.infinity
    for s in strokes {
      for i in stride(from: 0, to: s.count - 2, by: 3) {
        minX = min(minX, s[i]); maxX = max(maxX, s[i]); minY = min(minY, s[i + 1]); maxY = max(maxY, s[i + 1])
      }
    }
    guard minX.isFinite else { return nil }
    let pad = 16.0
    let side = max(maxX - minX, maxY - minY) + 2 * pad
    let scale = min(2.0, 4096 / side)
    let w = Int(((maxX - minX + 2 * pad) * scale).rounded(.up))
    let h = Int(((maxY - minY + 2 * pad) * scale).rounded(.up))
    guard let ctx = CGContext(
      data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
    else { return nil }
    ctx.setFillColor(gray: 1, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    // Canvas y runs down: flip, then canvas points to pixels.
    ctx.translateBy(x: 0, y: CGFloat(h))
    ctx.scaleBy(x: scale, y: -scale)
    ctx.translateBy(x: pad - minX, y: pad - minY)
    ctx.setStrokeColor(gray: 0.1, alpha: 1)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    for (k, s) in strokes.enumerated() {
      let points = stride(from: 0, to: s.count - 2, by: 3).map { CGPoint(x: s[$0], y: s[$0 + 1]) }
      guard let first = points.first else { continue }
      ctx.setLineWidth(max(1.5, k < widths.count ? widths[k] : 3))
      if points.count == 1 {
        ctx.move(to: first)
        ctx.addLine(to: first)
      } else {
        ctx.addLines(between: points)
      }
      ctx.strokePath()
    }
    return ctx.makeImage()
  }

  static func read(_ strokes: [[Double]], _ widths: [Double]) -> String {
    guard let image = image(strokes, widths) else { return "" }
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = true
    request.automaticallyDetectsLanguage = true
    do {
      try VNImageRequestHandler(cgImage: image).perform([request])
    } catch {
      return ""
    }
    // Top to bottom (Vision's y runs up), then left to right on a line.
    let lines = (request.results ?? []).sorted {
      abs($0.boundingBox.midY - $1.boundingBox.midY) > min($0.boundingBox.height, $1.boundingBox.height) / 2
        ? $0.boundingBox.midY > $1.boundingBox.midY
        : $0.boundingBox.minX < $1.boundingBox.minX
    }
    return lines.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
  }
}

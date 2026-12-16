import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let previewWorker = DispatchQueue(label: "org.edgecraftlabs.optiq.pdf-preview")

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "optiq/pdf-preview",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [worker = previewWorker] call, result in
      guard call.method == "renderPage" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let args = call.arguments as? [String: Any],
            let bytes = args["pdf"] as? FlutterStandardTypedData,
            let index = args["page"] as? Int,
            index >= 0, index < Int.max,
            !bytes.data.isEmpty, bytes.data.count <= 24 * 1024 * 1024
      else {
        result(FlutterError(code: "invalid_preview", message: "Invalid PDF preview request.", details: nil))
        return
      }
      worker.async {
        let preview = autoreleasepool { Self.renderPage(bytes.data, at: index) }
        DispatchQueue.main.async {
          if let preview {
            result(preview)
          } else {
            result(FlutterError(code: "preview_failed", message: "Unable to render this PDF page.", details: nil))
          }
        }
      }
    }
  }

  private static func renderPage(_ data: Data, at index: Int) -> [String: Any]? {
    guard let provider = CGDataProvider(data: data as CFData),
          let document = CGPDFDocument(provider),
          index < document.numberOfPages,
          let page = document.page(at: index + 1)
    else { return nil }
    let crop = page.getBoxRect(.cropBox)
    let rotated = page.rotationAngle % 180 != 0
    let width = rotated ? crop.height : crop.width
    let height = rotated ? crop.width : crop.height
    guard width.isFinite, height.isFinite, width > 0, height > 0 else { return nil }
    let scale = 1440 / max(width, height)
    let size = CGSize(width: max(1, (width * scale).rounded()),
                      height: max(1, (height * scale).rounded()))
    let target = CGRect(origin: .zero, size: size)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    let renderer = UIGraphicsImageRenderer(size: size, format: format)
    let png = renderer.pngData { ctx in
      let cg = ctx.cgContext
      cg.setFillColor(UIColor.white.cgColor)
      cg.fill(target)
      cg.translateBy(x: 0, y: size.height)
      cg.scaleBy(x: 1, y: -1)
      cg.concatenate(page.getDrawingTransform(.cropBox, rect: target, rotate: 0, preserveAspectRatio: true))
      cg.drawPDFPage(page)
    }
    return ["png": FlutterStandardTypedData(bytes: png), "pageCount": document.numberOfPages]
  }
}

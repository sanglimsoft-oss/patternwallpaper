import Flutter
import UIKit
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "patternwallpaper/subject",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler { call, result in
      guard call.method == "subjectMask" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let data = (call.arguments as? FlutterStandardTypedData)?.data else {
        result(nil)
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        let mask = AppDelegate.subjectMask(data)
        DispatchQueue.main.async { result(mask) }
      }
    }
  }

  /// One byte per pixel from Vision's subject lifting; nil before iOS 17.
  private static func subjectMask(_ data: Data) -> [String: Any]? {
    guard #available(iOS 17.0, *), let image = UIImage(data: data)?.cgImage else {
      return nil
    }
    let request = VNGenerateForegroundInstanceMaskRequest()
    let handler = VNImageRequestHandler(cgImage: image)
    guard (try? handler.perform([request])) != nil,
      let observation = request.results?.first,
      let buffer = try? observation.generateScaledMaskForImage(
        forInstances: observation.allInstances, from: handler),
      CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent32Float
    else {
      return nil
    }
    CVPixelBufferLockBaseAddress(buffer, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
    let width = CVPixelBufferGetWidth(buffer)
    let height = CVPixelBufferGetHeight(buffer)
    let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
    var mask = Data(count: width * height)
    mask.withUnsafeMutableBytes { (out: UnsafeMutableRawBufferPointer) in
      for y in 0..<height {
        let row = (base + y * rowBytes).assumingMemoryBound(to: Float32.self)
        for x in 0..<width {
          out[y * width + x] = UInt8(max(0, min(1, row[x])) * 255)
        }
      }
    }
    return ["width": width, "height": height, "mask": FlutterStandardTypedData(bytes: mask)]
  }
}

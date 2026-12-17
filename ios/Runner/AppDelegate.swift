import Flutter
import UIKit
import AVFoundation

@main
@objc class AppDelegate: FlutterAppDelegate {
  private let preview = AdhanPreview()

  override func applicationWillResignActive(_ application: UIApplication) {
    preview.stop()
    super.applicationWillResignActive(application)
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let registrar = registrar(forPlugin: "PrayerNotificationSettings") {
      let channel = FlutterMethodChannel(name: "com.wisam.salatTime/notification_settings",
                                         binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        guard call.method == "open" else {
          result(FlutterMethodNotImplemented)
          return
        }
        let destination: String
        if #available(iOS 16.0, *) {
          destination = UIApplication.openNotificationSettingsURLString
        } else if #available(iOS 15.4, *) {
          destination = UIApplicationOpenNotificationSettingsURLString
        } else {
          result(false)
          return
        }
        guard let url = URL(string: destination) else {
          result(false)
          return
        }
        UIApplication.shared.open(url, options: [:]) { opened in result(opened) }
      }
    }
    if let registrar = registrar(forPlugin: "AdhanPreview") {
      let channel = FlutterMethodChannel(name: "com.wisam.salatTime/adhan_preview/v1",
                                         binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { [preview = self.preview] call, result in
        switch call.method {
        case "play":
          let args = call.arguments as? [String: String]
          result(preview.play(args?["ios"]))
        case "stop":
          preview.stop()
          result(nil)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

private final class AdhanPreview {
  private var player: AVAudioPlayer?

  func stop() {
    player?.stop()
    player = nil
  }

  func play(_ file: String?) -> Bool {
    stop()
    guard UIApplication.shared.applicationState == .active,
          let file = file, !file.contains("/"),
          let url = Bundle.main.url(forResource: file, withExtension: nil),
          let next = try? AVAudioPlayer(contentsOf: url) else { return false }
    player = next
    return next.play()
  }
}

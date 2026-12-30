import UIKit
import Flutter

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

    let playbackUi = FlutterMethodChannel(
      name: "com.golive.app/playback_ui",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    playbackUi.setMethodCallHandler { call, result in
      guard call.method == "getPlaybackHost" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let externalDisplay = UIScreen.screens.dropFirst().contains { $0.mirrored == nil }
      result([
        "hostTransportHud": externalDisplay,
        "kind": externalDisplay ? "external_display" : "none",
      ] as [String: Any])
    }
  }

}

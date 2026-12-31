import UIKit
import CFNetwork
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

    let proxyChannel = FlutterMethodChannel(
      name: "com.golive.app/proxy",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    proxyChannel.setMethodCallHandler { call, result in
      guard call.method == "getSystemProxy" else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(Self.readSystemProxy())
    }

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

  private static func readSystemProxy() -> [String: Any?] {
    guard let dict = CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String: Any] else {
      return [:]
    }
    var response: [String: Any?] = [:]
    if (dict[kCFNetworkProxiesHTTPEnable as String] as? Int) == 1 {
      response["httpHost"] = dict[kCFNetworkProxiesHTTPProxy as String] as? String
      response["httpPort"] = dict[kCFNetworkProxiesHTTPPort as String] as? Int
    }
    if (dict[kCFNetworkProxiesHTTPSEnable as String] as? Int) == 1 {
      response["httpsHost"] = dict[kCFNetworkProxiesHTTPSProxy as String] as? String
      response["httpsPort"] = dict[kCFNetworkProxiesHTTPSPort as String] as? Int
    }
    if (dict[kCFNetworkProxiesSOCKSEnable as String] as? Int) == 1 {
      response["socksHost"] = dict[kCFNetworkProxiesSOCKSProxy as String] as? String
      response["socksPort"] = dict[kCFNetworkProxiesSOCKSPort as String] as? Int
    }
    if (dict[kCFNetworkProxiesProxyAutoConfigEnable as String] as? Int) == 1 {
      response["pacUrl"] = dict[kCFNetworkProxiesProxyAutoConfigURLString as String] as? String
    }
    if let exceptions = dict[kCFNetworkProxiesExceptionsList as String] as? [String] {
      response["bypass"] = exceptions
    }
    return response
  }

}

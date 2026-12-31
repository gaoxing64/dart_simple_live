import Cocoa
import CFNetwork
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let proxyChannel = FlutterMethodChannel(
      name: "com.golive.app/proxy",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    proxyChannel.setMethodCallHandler { call, result in
      guard call.method == "getSystemProxy" else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(Self.readSystemProxy())
    }

    super.awakeFromNib()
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

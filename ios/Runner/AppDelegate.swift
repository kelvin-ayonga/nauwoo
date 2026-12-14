import Flutter
import UIKit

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

    // Opens a web address in the default browser.
    if let messenger = engineBridge.pluginRegistry.registrar(forPlugin: "NauwooOpenUrl")?
      .messenger()
    {
      FlutterMethodChannel(name: "nauwoo/open_url", binaryMessenger: messenger)
        .setMethodCallHandler { call, result in
          if call.method == "open", let s = call.arguments as? String,
            let url = URL(string: s), url.scheme == "http" || url.scheme == "https"
          {
            UIApplication.shared.open(url, options: [:]) { result($0) }
          } else {
            result(FlutterMethodNotImplemented)
          }
        }
    }
  }
}

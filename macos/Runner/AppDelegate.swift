import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  /// Tells the Dart side about files opened from Finder.
  private var channel: FlutterMethodChannel?
  private var pending: String?
  private var dartReady = false

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  override func applicationDidFinishLaunching(_ notification: Notification) {
    if let controller = mainFlutterWindow?.contentViewController as? FlutterViewController {
      let ch = FlutterMethodChannel(
        name: "nauwoo/open_file",
        binaryMessenger: controller.engine.binaryMessenger
      )
      ch.setMethodCallHandler { [weak self] call, result in
        guard let self = self else { return result(nil) }
        if call.method == "initial" {
          // The app is listening now; hand over a file that opened it.
          self.dartReady = true
          let path = self.pending
          self.pending = nil
          result(path)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
      channel = ch

      // Opens a web address in the default browser.
      let urlChannel = FlutterMethodChannel(
        name: "nauwoo/open_url",
        binaryMessenger: controller.engine.binaryMessenger
      )
      urlChannel.setMethodCallHandler { call, result in
        if call.method == "open", let s = call.arguments as? String,
          let url = URL(string: s), url.scheme == "http" || url.scheme == "https"
        {
          result(NSWorkspace.shared.open(url))
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
    super.applicationDidFinishLaunching(notification)
  }

  override func application(_ sender: NSApplication, openFile filename: String) -> Bool {
    if dartReady, let ch = channel {
      ch.invokeMethod("open", arguments: filename)
    } else {
      pending = filename
    }
    return true
  }
}

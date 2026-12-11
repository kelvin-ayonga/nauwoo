import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()

    self.title = "Nauwoo"
    // Below this the app switches to its phone layout, which still works but
    // is not worth shrinking past.
    self.contentMinSize = NSSize(width: 480, height: 640)
    // First launch: a roomy, centered window. After that macOS restores the
    // size and position the user left it at.
    self.setContentSize(NSSize(width: 1100, height: 760))
    self.center()
    self.setFrameAutosaveName("NauwooMainWindow")
  }
}

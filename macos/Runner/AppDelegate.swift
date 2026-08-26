import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationDidFinishLaunching(_ notification: Notification) {
    super.applicationDidFinishLaunching(notification)

    // An update that was prepared but never installed, or one whose relaunch
    // helper was killed before it finished tidying up, leaves a staging
    // folder beside the app.
    DispatchQueue.global(qos: .utility).async { Updater.sweepLeftovers() }
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}

import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  var settingsWindowManager: SettingsWindowManager?

  @IBAction func openSettingsFromMenu(_ sender: Any?) {
    settingsWindowManager?.handleMenuOpenSettings()
  }

  override func applicationWillTerminate(_ notification: Notification) {
    settingsWindowManager?.shutdown()
    super.applicationWillTerminate(notification)
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}

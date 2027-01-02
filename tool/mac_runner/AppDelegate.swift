import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private var pencere: MainFlutterWindow? { mainFlutterWindow as? MainFlutterWindow }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return !(pencere?.tepside ?? false)
  }

  // Dock simgesine basılınca gizlenen pencere geri gelir.
  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag { pencere?.goster() }
    return true
  }

  // Cmd+Q ya da Mac kapanırken ofise haber verilir, sonra kapanır.
  override func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    guard let p = pencere, p.tepside else { return .terminateNow }
    p.bildir("kapaniyor")
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { sender.reply(toApplicationShouldTerminate: true) }
    return .terminateLater
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}

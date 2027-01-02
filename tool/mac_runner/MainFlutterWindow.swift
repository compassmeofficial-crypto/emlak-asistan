import Cocoa
import FlutterMacOS

// Pencere kapatılınca program üst menü çubuğundaki simgede çalışmaya devam eder (Windows'taki tepsi);
// uyku ve kapanış ofise bildirilir. Dart tarafı: lib/masaustu/ag/ag_pencere.dart
class MainFlutterWindow: NSWindow {
  private var kanal: FlutterMethodChannel?
  private var simge: NSStatusItem?
  private var acYazi = "Aç"
  private var cikisYazi = "Çıkış"

  var tepside: Bool { simge != nil }

  override func awakeFromNib() {
    let denetci = FlutterViewController()
    self.contentViewController = denetci
    self.title = "Compass Pro by Raina Kara"
    // Başlık çubuğu programla aynı lacivert.
    self.appearance = NSAppearance(named: .darkAqua)
    self.titlebarAppearsTransparent = true
    self.backgroundColor = NSColor(srgbRed: 0.043, green: 0.122, blue: 0.227, alpha: 1)
    self.minSize = NSSize(width: 1024, height: 680)
    self.isReleasedWhenClosed = false
    let alan = (self.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1600, height: 900)
    self.setFrame(alan, display: true)
    RegisterGeneratedPlugins(registry: denetci)

    let k = FlutterMethodChannel(name: "compass/pencere", binaryMessenger: denetci.engine.binaryMessenger)
    k.setMethodCallHandler { [weak self] cagri, sonuc in
      guard let b = self else { sonuc(nil); return }
      switch cagri.method {
      case "tepsiKur":
        let m = cagri.arguments as? [String: Any]
        b.acYazi = m?["ac"] as? String ?? b.acYazi
        b.cikisYazi = m?["cikis"] as? String ?? b.cikisYazi
        b.simgeKur(ipucu: m?["ipucu"] as? String ?? "Compass Pro")
        sonuc(nil)
      case "tepsiKaldir":
        b.simgeKaldir()
        sonuc(nil)
      case "klavyeyiVer":
        sonuc(nil)
      case "programOnde":
        sonuc(NSApp.isActive)
      case "kapat":
        b.simgeKaldir()
        sonuc(nil)
        NSApp.terminate(nil)
      default:
        sonuc(FlutterMethodNotImplemented)
      }
    }
    kanal = k

    let m = NSWorkspace.shared.notificationCenter
    m.addObserver(self, selector: #selector(uyku), name: NSWorkspace.willSleepNotification, object: nil)
    m.addObserver(self, selector: #selector(uyandi), name: NSWorkspace.didWakeNotification, object: nil)
    super.awakeFromNib()
  }

  func bildir(_ olay: String) { kanal?.invokeMethod(olay, arguments: nil) }

  @objc private func uyku() { bildir("uyku") }
  @objc private func uyandi() { bildir("uyandi") }

  override func close() {
    if tepside {
      self.orderOut(nil)
      bildir("tepside")
    } else {
      super.close()
    }
  }

  @objc func goster() {
    if self.isMiniaturized { self.deminiaturize(nil) }
    NSApp.activate(ignoringOtherApps: true)
    self.makeKeyAndOrderFront(nil)
    bildir("acildi")
  }

  @objc private func cikis() { bildir("cikis") }

  private func simgeKur(ipucu: String) {
    let s = simge ?? NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    if let r = NSApp.applicationIconImage.copy() as? NSImage {
      r.size = NSSize(width: 19, height: 19)
      s.button?.image = r
    }
    s.button?.toolTip = ipucu
    let menu = NSMenu()
    let a = NSMenuItem(title: acYazi, action: #selector(goster), keyEquivalent: "")
    let c = NSMenuItem(title: cikisYazi, action: #selector(cikis), keyEquivalent: "")
    a.target = self
    c.target = self
    menu.addItem(a)
    menu.addItem(.separator())
    menu.addItem(c)
    s.menu = menu
    simge = s
  }

  private func simgeKaldir() {
    if let s = simge { NSStatusBar.system.removeStatusItem(s) }
    simge = nil
  }
}

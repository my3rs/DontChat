import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    // 禁用系统级窗口状态恢复，避免 macOS 在启动后用历史状态覆盖 Flutter 侧恢复的窗口尺寸
    self.isRestorable = false
    let flutterViewController = FlutterViewController()
    flutterViewController.mouseTrackingMode = .inActiveApp
    let initialBg = SettingsWindowManager.resolvedCanvasColor(dark: nil)
    flutterViewController.backgroundColor = initialBg

    // 直接使用 macOS 原生无标题栏与纯不透明画布配置，避免第三方毛玻璃插件引入
    // NSVisualEffectView(.behindWindow) 与透明 Metal 图层带来的每帧全屏合成开销
    self.styleMask.insert(.fullSizeContentView)
    self.titlebarAppearsTransparent = true
    self.titleVisibility = .hidden
    self.isOpaque = true
    self.backgroundColor = initialBg

    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // 绑定基于独立 FlutterEngine 的原生 macOS 设置窗口管理器
    let manager = SettingsWindowManager(
      mainEngine: flutterViewController.engine,
      mainWindow: self,
      mainViewController: flutterViewController
    )
    if let appDelegate = NSApp.delegate as? AppDelegate {
      appDelegate.settingsWindowManager = manager
    }

    super.awakeFromNib()
  }
}

/// 管理原生 macOS 独立设置窗口（使用独立 FlutterEngine 运行 `settingsMain` 入口，
/// 并通过同进程 MethodChannel 在主窗口与设置窗口之间实时转发配置同步消息）。
final class SettingsWindowManager: NSObject, NSWindowDelegate {
  private static let channelName = "dontchat/settings_window"

  private weak var mainEngine: FlutterEngine?
  private weak var mainWindow: NSWindow?
  private weak var mainViewController: FlutterViewController?
  private var mainChannel: FlutterMethodChannel?

  private var settingsEngine: FlutterEngine?
  private var settingsWindow: NSWindow?
  private var settingsViewController: FlutterViewController?
  private var settingsChannel: FlutterMethodChannel?

  private var isDarkAppearance: Bool?
  private var pendingTabName: String?
  private var latestPiStatusPayload: [String: Any]?
  private var isShuttingDown = false

  init(
    mainEngine: FlutterEngine,
    mainWindow: NSWindow,
    mainViewController: FlutterViewController? = nil
  ) {
    self.mainEngine = mainEngine
    self.mainWindow = mainWindow
    self.mainViewController = mainViewController
    super.init()

    let channel = FlutterMethodChannel(
      name: Self.channelName,
      binaryMessenger: mainEngine.binaryMessenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handleMainEngineCall(call, result: result)
    }
    self.mainChannel = channel

    // 主窗口关闭时同步释放独立设置窗口及其引擎
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleMainWindowWillClose(_:)),
      name: NSWindow.willCloseNotification,
      object: mainWindow
    )
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  /// 响应 macOS 菜单栏「Preferences… (⌘,)」
  func handleMenuOpenSettings() {
    openOrFocusSettingsWindow(tabName: nil)
  }

  /// 应用退出或主窗口关闭时彻底关闭设置窗口并释放 FlutterEngine。
  func shutdown() {
    guard !isShuttingDown else { return }
    isShuttingDown = true

    if let window = settingsWindow {
      window.delegate = nil
      window.orderOut(nil)
      window.contentViewController = nil
      window.close()
    }
    settingsChannel?.setMethodCallHandler(nil)
    settingsChannel = nil
    settingsViewController = nil
    settingsWindow = nil

    settingsEngine?.shutDownEngine()
    settingsEngine = nil
  }

  @objc private func handleMainWindowWillClose(_ notification: Notification) {
    shutdown()
  }

  // MARK: - 主窗口 Channel 处理

  private func handleMainEngineCall(
    _ call: FlutterMethodCall,
    result: @escaping FlutterResult
  ) {
    switch call.method {
    case "openSettingsWindow":
      let args = call.arguments as? [String: Any]
      let tabName = args?["tab"] as? String
      if let piStatus = args?["piStatus"] as? [String: Any] {
        latestPiStatusPayload = piStatus
      }
      openOrFocusSettingsWindow(tabName: tabName)
      result(true)
    case "closeSettingsWindow":
      hideSettingsWindow()
      result(nil)
    case "setAppearance":
      if let args = call.arguments as? [String: Any],
         let dark = args["dark"] as? Bool {
        isDarkAppearance = dark
        applyMainWindowAppearance(dark: dark)
        applyAppearance(to: settingsWindow, dark: dark)
      }
      result(nil)
    case "broadcastSettingsSync":
      if let args = call.arguments as? [String: Any] {
        if let piStatus = args["piStatus"] as? [String: Any] {
          latestPiStatusPayload = piStatus
        }
        settingsChannel?.invokeMethod("onSettingsSync", arguments: args)
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - 设置窗口 Channel 处理

  private func handleSettingsEngineCall(
    _ call: FlutterMethodCall,
    result: @escaping FlutterResult
  ) {
    switch call.method {
    case "settingsReady":
      // 设置引擎首帧就绪后补发待切换的 Tab 与最新 Pi 运行时状态
      if let tab = pendingTabName {
        settingsChannel?.invokeMethod("onSelectSettingsTab", arguments: ["tab": tab])
        pendingTabName = nil
      }
      if let piStatus = latestPiStatusPayload {
        settingsChannel?.invokeMethod(
          "onSettingsSync",
          arguments: ["topic": "pi_status", "piStatus": piStatus]
        )
      }
      result(nil)
    case "closeSettingsWindow":
      hideSettingsWindow()
      result(nil)
    case "startDragging":
      if let window = settingsWindow, let event = NSApp.currentEvent {
        window.performDrag(with: event)
      }
      result(nil)
    case "toggleMaximize":
      settingsWindow?.zoom(nil)
      result(nil)
    case "setAppearance":
      if let args = call.arguments as? [String: Any],
         let dark = args["dark"] as? Bool {
        isDarkAppearance = dark
        applyMainWindowAppearance(dark: dark)
        applyAppearance(to: settingsWindow, dark: dark)
      }
      result(nil)
    case "broadcastSettingsSync":
      if let args = call.arguments as? [String: Any] {
        mainChannel?.invokeMethod("onSettingsSync", arguments: args)
      }
      result(nil)
    case "requestRestartPi":
      mainChannel?.invokeMethod("onRestartPiRequested", arguments: nil)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - 设置窗口生命周期

  private func openOrFocusSettingsWindow(tabName: String?) {
    if let existingWindow = settingsWindow {
      if let tabName {
        settingsChannel?.invokeMethod("onSelectSettingsTab", arguments: ["tab": tabName])
      }
      if let piStatus = latestPiStatusPayload {
        settingsChannel?.invokeMethod(
          "onSettingsSync",
          arguments: ["topic": "pi_status", "piStatus": piStatus]
        )
      }
      // 重新显示时刷新一次配置，确保与主窗口状态一致
      settingsChannel?.invokeMethod("onSettingsSync", arguments: ["topic": "reload"])
      existingWindow.makeKeyAndOrderFront(nil)
      NSApp.activate(ignoringOtherApps: true)
      return
    }

    pendingTabName = tabName

    let engine = FlutterEngine(name: "dontchat_settings", project: nil)
    guard engine.run(withEntrypoint: "settingsMain") else {
      return
    }
    RegisterGeneratedPlugins(registry: engine)

    let channel = FlutterMethodChannel(
      name: Self.channelName,
      binaryMessenger: engine.binaryMessenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handleSettingsEngineCall(call, result: result)
    }

    let vc = FlutterViewController(engine: engine, nibName: nil, bundle: nil)
    vc.mouseTrackingMode = .inActiveApp
    vc.backgroundColor = Self.resolvedCanvasColor(dark: isDarkAppearance)

    let visibleFrame = NSScreen.main?.visibleFrame
    let maxW = visibleFrame.map { max(860.0, $0.width - 80.0) } ?? 1060.0
    let maxH = visibleFrame.map { max(560.0, $0.height - 80.0) } ?? 700.0
    let defaultSize = NSSize(
      width: min(1060.0, maxW),
      height: min(700.0, maxH)
    )
    let origin = initialOrigin(for: defaultSize)
    let window = NSWindow(
      contentRect: NSRect(origin: origin, size: defaultSize),
      styleMask: [
        .titled,
        .closable,
        .miniaturizable,
        .resizable,
        .fullSizeContentView,
      ],
      backing: .buffered,
      defer: false
    )
    window.title = "设置"
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.isReleasedWhenClosed = false
    window.minSize = NSSize(width: 860, height: 560)
    window.contentViewController = vc
    window.delegate = self

    if let dark = isDarkAppearance {
      applyAppearance(to: window, dark: dark)
    } else {
      window.backgroundColor = Self.resolvedCanvasColor(dark: nil)
    }

    self.settingsEngine = engine
    self.settingsChannel = channel
    self.settingsViewController = vc
    self.settingsWindow = window

    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }

  private func hideSettingsWindow() {
    settingsWindow?.orderOut(nil)
  }

  /// 点击红叉关闭时仅隐藏窗口以便下次秒开；主窗口关闭/退出时再真正销毁。
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    if !isShuttingDown && sender === settingsWindow {
      hideSettingsWindow()
      return false
    }
    return true
  }

  private func initialOrigin(for size: NSSize) -> NSPoint {
    if let mainFrame = mainWindow?.frame {
      let x = mainFrame.midX - size.width / 2
      let y = mainFrame.midY - size.height / 2
      return NSPoint(x: x, y: y)
    }
    if let screenFrame = NSScreen.main?.visibleFrame {
      let x = screenFrame.midX - size.width / 2
      let y = screenFrame.midY - size.height / 2
      return NSPoint(x: x, y: y)
    }
    return NSPoint(x: 200, y: 200)
  }

  private func applyMainWindowAppearance(dark: Bool) {
    guard let window = mainWindow else { return }
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    let bg = Self.resolvedCanvasColor(dark: dark)
    window.backgroundColor = bg
    mainViewController?.backgroundColor = bg
  }

  private func applyAppearance(to window: NSWindow?, dark: Bool) {
    guard let window = window else { return }
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    let bg = Self.resolvedCanvasColor(dark: dark)
    window.backgroundColor = bg
    settingsViewController?.backgroundColor = bg
  }

  static func resolvedCanvasColor(dark: Bool?) -> NSColor {
    let effectiveDark: Bool
    if let dark {
      effectiveDark = dark
    } else {
      effectiveDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }
    if effectiveDark {
      return NSColor(red: 0x0E / 255.0, green: 0x10 / 255.0, blue: 0x14 / 255.0, alpha: 1.0)
    }
    return NSColor(red: 0xF2 / 255.0, green: 0xF3 / 255.0, blue: 0xF5 / 255.0, alpha: 1.0)
  }
}

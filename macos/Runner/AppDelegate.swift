import Cocoa
import Darwin
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  var settingsWindowManager: SettingsWindowManager?

  @IBAction func openSettingsFromMenu(_ sender: Any?) {
    settingsWindowManager?.handleMenuOpenSettings()
  }

  override func applicationWillTerminate(_ notification: Notification) {
    settingsWindowManager?.shutdown()
    // 兜底清理当前应用派生的后台子进程（如 pi 及其拉起的工具进程），防止残留孤儿进程
    terminateDescendantProcesses()
    super.applicationWillTerminate(notification)
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  /// 递归收集指定父进程下的所有后代进程 PID
  private func collectDescendantPids(of parentPid: pid_t, visited: inout Set<pid_t>) -> [pid_t] {
    let estimatedCount = proc_listchildpids(parentPid, nil, 0)
    guard estimatedCount > 0 else { return [] }

    let capacity = Int(estimatedCount) + 16
    var buffer = [pid_t](repeating: 0, count: capacity)
    let bytes = proc_listchildpids(
      parentPid,
      &buffer,
      Int32(capacity * MemoryLayout<pid_t>.stride)
    )
    guard bytes > 0 else { return [] }

    let actualCount = Int(bytes) / MemoryLayout<pid_t>.stride
    var result: [pid_t] = []
    for pid in buffer.prefix(actualCount) where pid > 0 && !visited.contains(pid) {
      visited.insert(pid)
      result.append(pid)
      result.append(contentsOf: collectDescendantPids(of: pid, visited: &visited))
    }
    return result
  }

  /// 优雅中止当前应用残留的子进程；若 1 秒内未退出则强制结束
  private func terminateDescendantProcesses() {
    var visited: Set<pid_t> = [getpid()]
    let childPids = collectDescendantPids(of: getpid(), visited: &visited)
    guard !childPids.isEmpty else { return }

    for pid in childPids {
      kill(pid, SIGTERM)
    }

    let deadline = Date().addingTimeInterval(1.0)
    while Date() < deadline {
      let hasAlive = childPids.contains { kill($0, 0) == 0 }
      if !hasAlive {
        return
      }
      Thread.sleep(forTimeInterval: 0.05)
    }

    for pid in childPids where kill(pid, 0) == 0 {
      kill(pid, SIGKILL)
    }
  }
}

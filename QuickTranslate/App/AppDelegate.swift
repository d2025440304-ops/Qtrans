import AppKit

/// 应用代理：组合根（composition root）。
///
/// 持有 `AppContext` 并在 `applicationDidFinishLaunching` 中预初始化
/// 热键与窗口，保证「App Running -> Services Ready -> Hotkey Ready」
/// 的常驻架构（PERFORMANCE.md §3：禁止在热键触发后才初始化核心组件）。
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let appContext = AppContext()

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let existing = Self.runningInstance {
            // 重新构建后旧实例常处于「正在退出但未被系统回收」状态：
            // 若此时新实例也退出，会出现两个进程都不持有热键，快捷键失灵。
            // 改为接管：请旧实例退出、等它释放热键后，再由本实例注册。
            AppLogger.app.notice("Another instance found (pid \(existing.processIdentifier)); taking over")
            existing.terminate()
            Task { @MainActor in
                await Self.waitForTermination(of: existing, timeout: .seconds(2))
                appContext.start()
            }
            return
        }
        AppLogger.app.info("Application did finish launching")
        appContext.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // 菜单栏常驻应用：翻译窗口关闭不应退出。
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        // 退出前停止热键重试并注销，避免残留 Carbon 事件处理器。
        appContext.stop()
    }

    /// 同 bundle ID 的其他运行实例。`NSRunningApplication` 列表本身只包含
    /// 仍在运行的进程，无需再用 `kill(pid, 0)` 探测——该探测对「已退出但
    /// 未被 launchd 回收」的进程仍返回成功，正是热键被误杀的直接原因。
    private static var runningInstance: NSRunningApplication? {
        guard let bundleID = Bundle.main.bundleIdentifier else { return nil }
        return NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .first { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
    }

    /// 等待旧实例彻底退出，保证其释放全局热键后再注册，避免 hotKeyAlreadyRegistered。
    /// 超时后直接继续：注册失败时 `AppContext` 已有 5s 重试兜底。
    private static func waitForTermination(of app: NSRunningApplication, timeout: Duration) async {
        let deadline = ContinuousClock.now + timeout
        while !app.isTerminated, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }
}

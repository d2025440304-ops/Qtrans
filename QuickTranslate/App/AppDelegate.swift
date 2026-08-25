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
        guard !Self.hasRunningInstance else {
            AppLogger.app.error("Another QuickTranslate instance is running; exiting.")
            NSApp.terminate(nil)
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

    private static var hasRunningInstance: Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        return NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .contains { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier && Self.isProcessAlive($0.processIdentifier) }
    }

    /// `isTerminated` 由 launchd 异步回收，进程刚退出时可能短暂为 false。
    /// 用 `kill(pid, 0)` 做一次系统级确认。
    private static func isProcessAlive(_ pid: pid_t) -> Bool {
        kill(pid, 0) == 0
    }
}

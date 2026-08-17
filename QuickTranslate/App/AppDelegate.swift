import AppKit

/// 应用代理。
///
/// Phase 1 起将作为组合根持有 `AppContext`，在
/// `applicationDidFinishLaunching` 中预初始化热键与窗口
/// （PERFORMANCE.md §3：禁止在热键触发后才初始化核心组件）。
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        AppLogger.app.info("Application did finish launching")
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // 菜单栏常驻应用：翻译窗口关闭不应退出。
        false
    }
}

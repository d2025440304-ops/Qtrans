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
        AppLogger.app.info("Application did finish launching")
        appContext.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // 菜单栏常驻应用：翻译窗口关闭不应退出。
        false
    }
}

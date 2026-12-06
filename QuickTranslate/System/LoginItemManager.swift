import AppKit
import ServiceManagement

/// 登录自启管理（SMAppService）。
///
/// 全局热键只能由运行中的进程响应（macOS 系统限制），应用一旦退出热键即失效。
/// 登录自启让应用随登录静默常驻菜单栏，保证「任意时刻按下热键窗口立即出现」。
enum LoginItemManager {
    /// 当前是否已注册（含等待用户批准）。
    static var isEnabled: Bool {
        switch SMAppService.mainApp.status {
        case .enabled, .requiresApproval: true
        default: false
        }
    }

    /// 设置页开关：显式注册/注销。
    static func setEnabled(_ enabled: Bool) async {
        do {
            if enabled {
                guard SMAppService.mainApp.status != .enabled else { return }
                try SMAppService.mainApp.register()
                AppLogger.app.info("Login item registered by user")
            } else {
                try await SMAppService.mainApp.unregister()
                AppLogger.app.info("Login item unregistered by user")
            }
        } catch {
            // 开发环境（未安装到 /Applications）失败属正常，仅记录。
            AppLogger.app.error("Login item update failed: \(String(describing: error), privacy: .public)")
        }
    }

    /// 确保登录项已注册；已注册或待审批时直接返回，避免重复注册。
    /// 异步调用（AppContext.start 中 detached）：SMAppService 注册
    /// 走 Launch Services，可能阻塞，不放在启动主路径上。
    static func enableIfNeeded() async {
        let status = SMAppService.mainApp.status
        switch status {
        case .enabled, .requiresApproval:
            return
        case .notRegistered, .notFound:
            await register()
        @unknown default:
            await register()
        }
    }

    private static func register() async {
        do {
            // SMAppService.register 是同步 API，但走 Launch Services 可能阻塞；
            // 本函数整体在 detached Task 中调用，不占用主线程。
            try SMAppService.mainApp.register()
            AppLogger.app.info("Login item registered")
        } catch {
            // 开发环境（Xcode 直接运行、app 未安装到 Applications）注册失败属正常，
            // 不影响应用本身运行，仅记录日志（AGENTS.md §6）。
            AppLogger.app.error("Login item registration failed: \(String(describing: error), privacy: .public)")
        }
    }
}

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
        // 先应用外观设置，避免设置窗口/面板在启动瞬间闪回系统外观。
        AppSettings().appearance.apply()
        // 单实例接管只发生在生产实例之间：测试宿主与 DerivedData 开发
        // 实例不接管任何实例（否则并发测试/CI 会互相杀掉对方的测试宿主，
        // runner 报 "exited with code 0 before finishing running tests"；
        // 测试更无权终止用户正在使用的正式实例）。热键冲突由 AppContext
        // 的注册失败重试兜底。
        if Self.participatesInTakeover, let existing = Self.runningInstance {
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

    /// 本实例是否参与单实例接管：生产实例（/Applications 等正式安装）才参与。
    /// 测试宿主（XCTest/Swift Testing 运行器）与 DerivedData 下的开发实例
    /// 不参与，避免并发测试互相残杀或误杀用户正在使用的正式实例。
    nonisolated static var participatesInTakeover: Bool {
        !isTestHost(environment: ProcessInfo.processInfo.environment)
            && !isDevelopmentArtifact(bundleURL: Bundle.main.bundleURL)
    }

    /// 是否为测试宿主：XCTest 运行器会向宿主进程注入该环境变量。
    /// 判定统一由 `RunEnvironment` 提供，与日志隔离共用同一条件。
    /// 参数化便于单测注入。
    nonisolated static func isTestHost(environment: [String: String]) -> Bool {
        RunEnvironment.isTestHost(environment: environment)
    }

    /// 是否为 Xcode 构建产物（DerivedData）中的开发/测试实例。
    /// 参数化便于单测注入。
    nonisolated static func isDevelopmentArtifact(bundleURL: URL?) -> Bool {
        bundleURL?.path.contains("/DerivedData/") == true
    }

    /// 同 bundle ID 的其他运行实例。`NSRunningApplication` 列表本身只包含
    /// 仍在运行的进程，无需再用 `kill(pid, 0)` 探测——该探测对「已退出但
    /// 未被 launchd 回收」的进程仍返回成功，正是热键被误杀的直接原因。
    /// DerivedData 下的实例（测试宿主/开发运行）被排除，不被生产实例接管。
    private static var runningInstance: NSRunningApplication? {
        guard let bundleID = Bundle.main.bundleIdentifier else { return nil }
        return NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .first {
                $0.processIdentifier != ProcessInfo.processInfo.processIdentifier
                    && !isDevelopmentArtifact(bundleURL: $0.bundleURL)
            }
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

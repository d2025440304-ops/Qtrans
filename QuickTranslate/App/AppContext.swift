import AppKit
import Foundation

/// 应用上下文：组合根持有的核心组件容器（ARCHITECTURE.md §11）。
///
/// App（组合根）负责装配 System 组件；System 组件之间不直接引用，
/// 通过组合根注入回调协作，禁止 System -> ViewModel。
@MainActor
final class AppContext: ObservableObject {
    /// 窗口管理器在启动时创建（PERFORMANCE.md §4 预初始化）。
    /// 翻译服务由组合根持有并注入，缓存/熔断状态不随 View 重建丢失。
    let windowManager: WindowManager

    init() {
        windowManager = WindowManager(
            translationService: TranslationService(),
            dictionaryService: DictionaryService()
        )
    }

    /// 热键注册失败原因；nil 表示热键可用。菜单栏据此显示警告，
    /// 避免用户在热键被其他实例/应用占用时无从判断（PRODUCT.md §5）。
    @Published private(set) var hotkeyError: String?

    private var hotkeyManager: GlobalHotkeyManager?
    private var retryTask: Task<Void, Never>?
    /// 注册失败后的重试间隔。占用常为临时（其他实例/应用先注册），
    /// 周期性重试可在冲突解除后自动恢复，无需用户重启应用。
    private static let retryInterval: Duration = .seconds(5)

    /// 由 AppDelegate 在 `applicationDidFinishLaunching` 调用。
    func start() {
        // 预创建翻译面板：首次热键唤起零创建成本（PERFORMANCE.md §4）。
        windowManager.prepare()
        registerHotkey()
        // 登录自启注册（Launch Services）可能阻塞主线程 100ms+，
        // 放到后台执行，不拖慢启动路径（PERFORMANCE.md §3）。
        Task.detached(priority: .userInitiated) {
            await LoginItemManager.enableIfNeeded()
        }
    }

    private func registerHotkey() {
        let hotkey = GlobalHotkeyManager(
            keyCode: AppDefaults.Hotkey.keyCode,
            modifiers: AppDefaults.Hotkey.modifiers
        ) { [weak windowManager] in
            // 热键回调只做一件事：切换翻译窗口（ARCHITECTURE.md §6）。
            windowManager?.toggle()
        }
        do {
            try hotkey.register()
            hotkeyManager = hotkey
            hotkeyError = nil
        } catch {
            // 热键注册失败不崩溃（AGENTS.md §6），记录后菜单栏仍可用。
            AppLogger.hotkey.error("Hotkey registration failed: \(String(describing: error), privacy: .public)")
            hotkeyError = "\(AppDefaults.Hotkey.description) 注册失败，可能被其他应用或已运行的 QuickTranslate 占用，将自动重试。"
            scheduleRetry(with: hotkey)
        }
    }

    /// 注册失败后周期性重试；成功后停止。
    /// 任务持有传入的 manager，保证重试期间回调对象不被释放。
    private func scheduleRetry(with manager: GlobalHotkeyManager) {
        guard retryTask == nil else { return }
        retryTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.retryInterval)
                guard let self, !Task.isCancelled else { return }
                do {
                    try manager.register()
                    self.hotkeyManager = manager
                    self.hotkeyError = nil
                    self.retryTask = nil
                    AppLogger.hotkey.info("Global hotkey registered after retry")
                    return
                } catch {
                    // 保持失败提示与重试状态，等待下一轮。
                }
            }
        }
    }

    /// 退出前清理：停止重试、注销热键。
    func stop() {
        retryTask?.cancel()
        retryTask = nil
        hotkeyManager?.unregister()
    }
}

/// 应用默认配置。用户可配置项在 Phase 7 迁移到 Settings。
enum AppDefaults {
    enum Hotkey {
        /// 默认 Ctrl+Cmd+M。双修饰键 + 冷门字母，几乎无全局占用，也不干扰
        /// 其他应用的基础快捷键（Cmd+Z 之类会劫持全局撤销，明确排除）。
        static let keyCode: UInt32 = 0x2E // kVK_ANSI_M
        static let modifiers: UInt32 = 0x1000 | 0x0100 // controlKey | cmdKey
        static var description: String { "⌃⌘M" }
    }

}

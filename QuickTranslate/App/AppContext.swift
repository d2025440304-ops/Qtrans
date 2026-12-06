import AppKit
import Foundation

/// 应用上下文：组合根持有的核心组件容器（ARCHITECTURE.md §11）。
@MainActor
final class AppContext: ObservableObject {
    /// 窗口管理器在启动时创建（PERFORMANCE.md §4 预初始化）。
    let windowManager: WindowManager
    /// 翻译服务由组合根持有：设置页可查看/清空缓存，运行时共享同一份。
    let translationService: TranslationService

    /// 热键注册失败原因；nil 表示热键可用。
    @Published private(set) var hotkeyError: String?

    private var hotkeyManager: GlobalHotkeyManager?
    /// 当前实际生效的快捷键（用于切换后恢复默认时判断是否需要重新注册）。
    private var activeHotkey: HotkeyConfig?
    private var retryTask: Task<Void, Never>?
    private static let retryInterval: Duration = .seconds(5)

    init() {
        let service = TranslationService()
        translationService = service
        windowManager = WindowManager(
            translationService: service,
            dictionaryService: DictionaryService()
        )
    }

    /// 由 AppDelegate 在 `applicationDidFinishLaunching` 调用。
    func start() {
        windowManager.prepare()
        registerHotkey(AppSettings().hotkey)
        // 登录自启注册（Launch Services）可能阻塞主线程 100ms+，放到后台。
        Task.detached(priority: .userInitiated) {
            await LoginItemManager.enableIfNeeded()
        }
    }

    /// 设置页录制新快捷键后调用：注册成功才替换并持久化。
    func updateHotkey(_ config: HotkeyConfig) {
        guard config.isValid else {
            hotkeyError = "快捷键至少需要一个修饰键。"
            return
        }
        // 录制期间热键被暂停，即使录制的是原快捷键也要重新注册。
        if config == activeHotkey, hotkeyError == nil, hotkeyManager != nil {
            return
        }

        let manager = makeManager(config)
        do {
            // 先注册新热键，成功后再释放旧热键，避免切换失败后无键可用。
            try manager.register()
            hotkeyManager?.unregister()
            hotkeyManager = manager
            activeHotkey = config
            retryTask?.cancel()
            retryTask = nil
            hotkeyError = nil
            var settings = AppSettings()
            settings.hotkey = config
            AppLogger.hotkey.info("Global hotkey updated")
        } catch {
            AppLogger.hotkey.error(
                "Hotkey update failed: \(String(describing: error), privacy: .public)"
            )
            hotkeyError = "\(config.description) 注册失败，可能被其他应用占用；已恢复原快捷键。"
            resumeHotkey()
        }
    }

    /// 恢复默认 ⌃⌘M。
    func resetHotkey() {
        updateHotkey(.default)
    }

    /// 录制快捷键期间暂停全局热键：否则当前热键会拦截录制事件。
    func suspendHotkey() {
        hotkeyManager?.unregister()
        hotkeyManager = nil
        retryTask?.cancel()
        retryTask = nil
    }

    /// 录制结束（或新热键注册失败）后恢复原热键。
    func resumeHotkey() {
        guard hotkeyManager == nil else { return }
        registerHotkey(activeHotkey ?? AppSettings().hotkey)
    }

    /// 退出前清理：停止重试、注销热键。
    func stop() {
        retryTask?.cancel()
        retryTask = nil
        hotkeyManager?.unregister()
    }

    // MARK: - Private

    private func registerHotkey(_ config: HotkeyConfig) {
        let hotkey = makeManager(config)
        do {
            try hotkey.register()
            hotkeyManager = hotkey
            activeHotkey = config
            hotkeyError = nil
        } catch {
            AppLogger.hotkey.error(
                "Hotkey registration failed: \(String(describing: error), privacy: .public)"
            )
            hotkeyError = "\(config.description) 注册失败，可能被其他应用或已运行的 QuickTranslate 占用，将自动重试。"
            scheduleRetry(with: hotkey)
        }
    }

    private func makeManager(_ config: HotkeyConfig) -> GlobalHotkeyManager {
        GlobalHotkeyManager(keyCode: config.keyCode, modifiers: config.modifiers) { [weak windowManager] in
            // 热键回调只做一件事：切换翻译窗口（ARCHITECTURE.md §6）。
            windowManager?.toggle()
        }
    }

    /// 注册失败后周期性重试；成功后停止。
    private func scheduleRetry(with manager: GlobalHotkeyManager) {
        guard retryTask == nil else { return }
        retryTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.retryInterval)
                guard let self, !Task.isCancelled else { return }
                do {
                    try manager.register()
                    self.hotkeyManager = manager
                    self.activeHotkey = AppSettings().hotkey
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
}

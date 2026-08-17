import AppKit
import Foundation

/// 应用上下文：组合根持有的核心组件容器（ARCHITECTURE.md §11）。
///
/// App（组合根）负责装配 System 组件；System 组件之间不直接引用，
/// 通过组合根注入回调协作，禁止 System -> ViewModel。
@MainActor
final class AppContext: ObservableObject {
    /// 窗口管理器在启动时创建（PERFORMANCE.md §4 预初始化）。
    let windowManager = WindowManager()

    private var hotkeyManager: GlobalHotkeyManager?

    /// 由 AppDelegate 在 `applicationDidFinishLaunching` 调用。
    func start() {
        registerHotkey()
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
        } catch {
            // 热键注册失败不崩溃（AGENTS.md §6），记录后菜单栏仍可用。
            AppLogger.hotkey.error("Hotkey registration failed: \(String(describing: error), privacy: .public)")
        }
    }
}

/// 应用默认配置。用户可配置项在 Phase 7 迁移到 Settings。
enum AppDefaults {
    enum Hotkey {
        /// 默认 Cmd+Shift+T（ADR-004）。
        static let keyCode: UInt32 = 0x11 // kVK_ANSI_T
        static let modifiers: UInt32 = 0x0100 | 0x0200 // cmdKey | shiftKey
        static var description: String { "⌘⇧T" }
    }

    enum TargetLanguage {
        /// 默认目标语言为英文（ADR-003：中文→英文），ISO 代码。
        static let code = "en"
        static var description: String { "中文 → English" }
    }
}

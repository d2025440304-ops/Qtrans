import Foundation
import os

/// 统一日志入口。
///
/// 隐私规则（AGENTS.md §8）：禁止记录用户原文、翻译内容、API Key、
/// 剪贴板内容、Access Token。
/// `os.Logger` 对动态字符串插值默认做脱敏（显示为 `<private>`），
/// 本项目一律不把用户内容写入日志，需要公开的仅限错误描述等非敏感信息。
enum AppLogger {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "com.dai.quicktranslate"

    /// 应用生命周期。
    static let app = Logger(subsystem: subsystem, category: "app")
    /// 全局热键。
    static let hotkey = Logger(subsystem: subsystem, category: "hotkey")
    /// 窗口管理。
    static let window = Logger(subsystem: subsystem, category: "window")
    /// 翻译流程（不含任何用户文本）。
    static let translation = Logger(subsystem: subsystem, category: "translation")
    /// 辅助功能（选中文字）。
    static let accessibility = Logger(subsystem: subsystem, category: "accessibility")
    /// 缓存。
    static let cache = Logger(subsystem: subsystem, category: "cache")
    /// 性能测量（仅记录毫秒数值）。
    static let perf = Logger(subsystem: subsystem, category: "perf")
}

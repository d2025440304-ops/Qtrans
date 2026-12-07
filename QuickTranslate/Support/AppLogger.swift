import Foundation
import os

/// 统一日志入口。
///
/// 隐私规则（AGENTS.md §8）：禁止记录用户原文、翻译内容、API Key、
/// 剪贴板内容、Access Token。
/// `os.Logger` 对动态字符串插值默认做脱敏（显示为 `<private>`），
/// 本项目一律不把用户内容写入日志，需要公开的仅限错误描述等非敏感信息。
enum AppLogger {
    /// 日志 subsystem。
    ///
    /// 单元测试跑在应用宿主进程里，bundle id 与正式实例相同；若共用 subsystem，
    /// 测试日志（mock provider、perf 埋点）会混进正式实例的 `log show` / Console
    /// 查询结果。测试宿主改用 `*.tests` 独立 subsystem，两者互不干扰。
    private static let subsystem: String = {
        let base = Bundle.main.bundleIdentifier ?? "com.dai.quicktranslate"
        return RunEnvironment.isTestHost() ? "\(base).tests" : base
    }()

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

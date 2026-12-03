import Foundation

/// 翻译方向（Phase 7 / ADR-003）。
///
/// `auto` 为默认：源语言自动检测，中文输入译成英文（zh→en），英文输入译成中文。
/// 固定方向映射到面板的方向覆盖能力（`TranslationViewModel.targetLanguageOverride`），
/// 面板内的手动切换仅当轮会话生效，唤起重置后恢复为设置中的默认方向。
enum TranslationDirection: String, CaseIterable, Sendable {
    /// 自动检测源语言（默认，zh→en / en→zh）。
    case auto
    /// 固定译成英文。
    case toEnglish
    /// 固定译成中文。
    case toChinese

    /// 固定方向的目标语言覆盖值；auto 交给自动检测（nil）。
    var targetOverride: String? {
        switch self {
        case .auto: nil
        case .toEnglish: "en"
        case .toChinese: "zh-CN"
        }
    }

    var displayName: String {
        switch self {
        case .auto: "自动（中英互译）"
        case .toEnglish: "中文 → English"
        case .toChinese: "English → 中文"
        }
    }
}

/// 用户设置（UserDefaults 持久化，Phase 7）。
///
/// 结构体注入 `UserDefaults` 便于测试隔离；UI 侧通过共享
/// `defaultDirectionKey` 的 `@AppStorage` 获得实时绑定。
struct AppSettings {
    static let defaultDirectionKey = "defaultTranslationDirection"

    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// 默认翻译方向（ADR-003：默认 zh→en，由 auto 模式承担）。
    /// 值非法或未设置时回退 auto，保证升级/手改 plist 后仍可用。
    var defaultDirection: TranslationDirection {
        get {
            TranslationDirection(rawValue: defaults.string(forKey: Self.defaultDirectionKey) ?? "") ?? .auto
        }
        set {
            defaults.set(newValue.rawValue, forKey: Self.defaultDirectionKey)
        }
    }
}

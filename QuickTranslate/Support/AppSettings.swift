import AppKit
import Foundation
import NaturalLanguage

/// 支持的语言（检测器可识别集合，ISO 代码与 Google/MyMemory 通用）。
///
/// 单一事实源：检测映射、设置选项、方向文案、发音语音都从这里取，
/// 新增一种语言只改这一处。
enum SupportedLanguage: String, CaseIterable, Sendable, Identifiable {
    case zhCN = "zh-CN"
    case zhTW = "zh-TW"
    case en
    case ja
    case ko
    case fr
    case de
    case es
    case ru
    case it
    case pt

    var id: String { rawValue }

    /// ISO 语言代码（即 rawValue，专名便于调用点阅读）。
    var code: String { rawValue }

    /// 展示名称（菜单与方向文案）。
    var displayName: String {
        switch self {
        case .zhCN: "简体中文"
        case .zhTW: "繁體中文"
        case .en: "English"
        case .ja: "日本語"
        case .ko: "한국어"
        case .fr: "Français"
        case .de: "Deutsch"
        case .es: "Español"
        case .ru: "Русский"
        case .it: "Italiano"
        case .pt: "Português"
        }
    }

    /// 系统语音的完整 BCP47 标签（`AVSpeechSynthesisVoice` 用）。
    var voiceCode: String {
        switch self {
        case .zhCN: "zh-CN"
        case .zhTW: "zh-TW"
        case .en: "en-US"
        case .ja: "ja-JP"
        case .ko: "ko-KR"
        case .fr: "fr-FR"
        case .de: "de-DE"
        case .es: "es-ES"
        case .ru: "ru-RU"
        case .it: "it-IT"
        case .pt: "pt-PT"
        }
    }

    /// 代码对应的展示名称；未知代码原样返回（Provider 可能给出表外代码）。
    static func named(_ code: String) -> String {
        if let known = SupportedLanguage(rawValue: code) {
            return known.displayName
        }
        switch code {
        case "id": return "Bahasa Indonesia"
        case "ms": return "Bahasa Melayu"
        case "vi": return "Tiếng Việt"
        case "th": return "ไทย"
        case "ar": return "العربية"
        case "nl": return "Nederlands"
        case "pl": return "Polski"
        case "tr": return "Türkçe"
        default: return code
        }
    }

    /// 检测器专用语言映射：在 11 个设置语种之外补齐常见语种（如印尼语 `id`），避免低置信或表外语种被误归为英文。
    static func detectedCode(for language: NLLanguage) -> String? {
        if let base = code(for: language) {
            return base
        }
        switch language {
        case .indonesian: return "id"
        case .malay: return "ms"
        case .vietnamese: return "vi"
        case .thai: return "th"
        case .arabic: return "ar"
        case .dutch: return "nl"
        case .polish: return "pl"
        case .turkish: return "tr"
        default: return nil
        }
    }

    /// 系统语言识别结果 → ISO 代码；表外语言返回 nil（由调用方按 auto 处理）。
    static func code(for language: NLLanguage) -> String? {
        switch language {
        case .english: return Self.en.rawValue
        case .simplifiedChinese: return Self.zhCN.rawValue
        case .traditionalChinese: return Self.zhTW.rawValue
        case .japanese: return Self.ja.rawValue
        case .korean: return Self.ko.rawValue
        case .french: return Self.fr.rawValue
        case .german: return Self.de.rawValue
        case .spanish: return Self.es.rawValue
        case .russian: return Self.ru.rawValue
        case .italian: return Self.it.rawValue
        case .portuguese: return Self.pt.rawValue
        default: return nil
        }
    }
}

/// 翻译面板布局：上下（原文上、译文下）或左右（译文左、原文右）。
enum PanelLayoutMode: String, CaseIterable, Sendable, Identifiable {
    case vertical
    case horizontal

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .vertical: "上下布局"
        case .horizontal: "左右布局"
        }
    }
}

/// LDFY 聚合接口的引擎类型（官方文档 type 参数：1=DeepL，2=Google，3=百度，4=有道）。
/// 各引擎在服务商侧独立计费额度，某引擎额度用完时在设置里切换即可恢复该链，默认 DeepL（质量最佳）。
enum LdfyEngine: String, CaseIterable, Sendable, Identifiable {
    case deepl = "1"
    case google = "2"
    case baidu = "3"
    case youdao = "4"

    var id: String { rawValue }

    /// 接口 type 参数值（即 rawValue）。
    var code: String { rawValue }

    var displayName: String {
        switch self {
        case .deepl: "DeepL"
        case .google: "Google"
        case .baidu: "百度"
        case .youdao: "有道"
        }
    }

    /// DeepL 模型参数（仅 DeepL 引擎生效）：质量优先的新一代模型。
    var deeplType: String? {
        self == .deepl ? "quality_optimized" : nil
    }
}

/// 常用翻译方案：固定的源→目标语言组合，在面板方向菜单中一键应用。
/// `sourceCode` 为 nil 表示源语言自动检测。
struct TranslationPreset: Codable, Equatable, Sendable, Identifiable {
    var id: UUID = UUID()
    var sourceCode: String?
    var targetCode: String

    /// 菜单展示名，如「日本語 → 简体中文」。
    var displayName: String {
        let source = sourceCode.map(SupportedLanguage.named) ?? "自动检测"
        return "\(source) → \(SupportedLanguage.named(targetCode))"
    }
}

/// 应用外观：跟随系统 / 强制浅色 / 强制深色。
enum AppAppearance: String, CaseIterable, Sendable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: "跟随系统"
        case .light: "浅色"
        case .dark: "深色"
        }
    }

    var symbolName: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    /// 应用到整个应用（设置窗口与翻译面板同步切换）。
    @MainActor
    func apply() {
        NSApp.appearance = nsAppearance
    }
}

/// 翻译面板文字大小。
enum TranslationTextSize: String, CaseIterable, Sendable, Identifiable {
    case compact
    case standard
    case large

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .compact: "紧凑"
        case .standard: "标准"
        case .large: "大号"
        }
    }

    var inputFontSize: CGFloat {
        switch self {
        case .compact: 13
        case .standard: 15
        case .large: 17
        }
    }

    var outputFontSize: CGFloat {
        switch self {
        case .compact: 14
        case .standard: 16
        case .large: 19
        }
    }
}

/// 输入防抖档位。
enum TranslationDebounce: String, CaseIterable, Sendable, Identifiable {
    case fast
    case balanced
    case relaxed

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .fast: "灵敏（120ms）"
        case .balanced: "均衡（250ms）"
        case .relaxed: "省流（400ms）"
        }
    }

    var duration: Duration {
        switch self {
        case .fast: .milliseconds(120)
        case .balanced: .milliseconds(250)
        case .relaxed: .milliseconds(400)
        }
    }
}

/// 全局热键配置：Carbon keyCode + Carbon 修饰键位。
struct HotkeyConfig: Equatable, Sendable {
    let keyCode: UInt32
    let modifiers: UInt32

    /// 默认 ⌃⌘M（ADR-004）。
    static let `default` = HotkeyConfig(keyCode: 0x2E, modifiers: 0x1000 | 0x0100)

    /// 至少一个修饰键：keyCode 0 是合法的 A 键。
    var isValid: Bool {
        modifiers != 0
    }

    /// 展示用组合键，顺序遵循 macOS 习惯：⌃⌥⇧⌘。
    var description: String {
        var text = ""
        if modifiers & 0x1000 != 0 { text += "⌃" }
        if modifiers & 0x0800 != 0 { text += "⌥" }
        if modifiers & 0x0200 != 0 { text += "⇧" }
        if modifiers & 0x0100 != 0 { text += "⌘" }
        return text + Self.keyName(for: keyCode)
    }

    /// NSEvent 修饰键 -> Carbon 修饰键。仅保留四个主修饰键。
    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        let flags = flags.intersection([.command, .option, .control, .shift])
        var result: UInt32 = 0
        if flags.contains(.control) { result |= 0x1000 }
        if flags.contains(.option) { result |= 0x0800 }
        if flags.contains(.shift) { result |= 0x0200 }
        if flags.contains(.command) { result |= 0x0100 }
        return result
    }

    /// 从录制事件生成配置；没有修饰键时返回 nil（避免劫持普通输入）。
    init?(event: NSEvent) {
        let modifiers = Self.carbonModifiers(from: event.modifierFlags)
        guard modifiers != 0 else { return nil }
        self.init(keyCode: UInt32(event.keyCode), modifiers: modifiers)
    }

    init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// 常见 ANSI 键位显示名；未知键回退为十六进制。
    static func keyName(for keyCode: UInt32) -> String {
        if let name = keyNames[keyCode] { return name }
        return String(format: "Key 0x%02X", keyCode)
    }

    private static let keyNames: [UInt32: String] = [
        0x00: "A", 0x01: "S", 0x02: "D", 0x03: "F", 0x04: "H", 0x05: "G",
        0x06: "Z", 0x07: "X", 0x08: "C", 0x09: "V", 0x0B: "B", 0x0C: "Q",
        0x0D: "W", 0x0E: "E", 0x0F: "R", 0x10: "Y", 0x11: "T", 0x12: "1",
        0x13: "2", 0x14: "3", 0x15: "4", 0x16: "6", 0x17: "5", 0x18: "=",
        0x19: "9", 0x1A: "7", 0x1B: "-", 0x1C: "8", 0x1D: "0", 0x1E: "]",
        0x1F: "O", 0x20: "U", 0x21: "[", 0x22: "I", 0x23: "P", 0x24: "↩",
        0x25: "L", 0x26: "J", 0x27: "'", 0x28: "K", 0x29: ";", 0x2A: "\\",
        0x2B: ",", 0x2C: "/", 0x2D: "N", 0x2E: "M", 0x2F: ".", 0x30: "⇥",
        0x31: "Space", 0x32: "`", 0x33: "⌫", 0x35: "Esc",
        0x37: "⌘", 0x38: "⇧", 0x39: "⇪", 0x3A: "⌥", 0x3B: "⌃",
        0x7A: "F1", 0x78: "F2", 0x63: "F3", 0x76: "F4", 0x60: "F5",
        0x61: "F6", 0x62: "F7", 0x64: "F8", 0x65: "F9", 0x6D: "F10",
        0x67: "F11", 0x6F: "F12", 0x73: "Home", 0x74: "Page Up",
        0x75: "⌦", 0x77: "End", 0x79: "Page Down",
        0x7B: "←", 0x7C: "→", 0x7D: "↓", 0x7E: "↑",
    ]
}

/// 用户设置（UserDefaults 持久化）。
///
/// 结构体注入 `UserDefaults` 便于测试隔离；UI 侧通过共享 key 的
/// `@AppStorage` 获得实时绑定，运行时在使用点读取，改动即时生效。
struct AppSettings {
    /// 旧键（enum 三选一方向），仅用于读取迁移，保留在 allKeys 里保证重置时清除。
    static let defaultDirectionKey = "defaultTranslationDirection"
    static let defaultTargetLanguageKey = "defaultTargetLanguageCode"
    static let panelLayoutKey = "panelLayout"
    static let translationPresetsKey = "translationPresets"
    static let ldfyEngineKey = "ldfyEngineType"
    static let appearanceKey = "appAppearance"
    static let autoReadSelectionKey = "autoReadSelection"
    static let pasteInstantTranslateKey = "pasteInstantTranslate"
    static let showKeyboardHintsKey = "showKeyboardHints"
    static let showDictionaryKey = "showDictionaryCard"
    static let textSizeKey = "translationTextSize"
    static let debounceKey = "translationDebounce"
    static let hotkeyKeyCodeKey = "hotkeyKeyCode"
    static let hotkeyModifiersKey = "hotkeyModifiers"

    static let allKeys = [
        defaultDirectionKey, defaultTargetLanguageKey, panelLayoutKey,
        translationPresetsKey, ldfyEngineKey, appearanceKey, autoReadSelectionKey,
        pasteInstantTranslateKey, showKeyboardHintsKey, showDictionaryKey,
        textSizeKey, debounceKey, hotkeyKeyCodeKey, hotkeyModifiersKey,
    ]

    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: - 翻译

    /// 默认目标语言；nil = 自动（英文→中文、其余→英文的中英互译传统行为）。
    ///
    /// 新键未写入时回退读取旧键的 enum 值并映射（toEnglish→en、toChinese→zh-CN），
    /// 保证升级后已有用户的方向选择不丢失；写入新键后以新键为准（空串表示自动）。
    var defaultTargetLanguageCode: String? {
        get {
            if defaults.object(forKey: Self.defaultTargetLanguageKey) != nil {
                let stored = defaults.string(forKey: Self.defaultTargetLanguageKey) ?? ""
                // 表外代码（手改 plist）回退为自动，避免把无效代码发给 Provider。
                guard !stored.isEmpty, SupportedLanguage(rawValue: stored) != nil else { return nil }
                return stored
            }
            switch defaults.string(forKey: Self.defaultDirectionKey) {
            case "toEnglish": return "en"
            case "toChinese": return "zh-CN"
            default: return nil
            }
        }
        set {
            defaults.set(newValue ?? "", forKey: Self.defaultTargetLanguageKey)
        }
    }

    /// LDFY 聚合接口使用的引擎，缺省 DeepL。
    var ldfyEngine: LdfyEngine {
        get {
            LdfyEngine(rawValue: defaults.string(forKey: Self.ldfyEngineKey) ?? "") ?? .deepl
        }
        set {
            defaults.set(newValue.rawValue, forKey: Self.ldfyEngineKey)
        }
    }

    /// 面板布局（上下/左右），缺省上下。
    var panelLayout: PanelLayoutMode {
        get {
            PanelLayoutMode(rawValue: defaults.string(forKey: Self.panelLayoutKey) ?? "") ?? .vertical
        }
        set {
            defaults.set(newValue.rawValue, forKey: Self.panelLayoutKey)
        }
    }

    /// 常用翻译方案（JSON 持久化）；损坏数据回退为空列表。
    var translationPresets: [TranslationPreset] {
        get {
            guard let data = defaults.data(forKey: Self.translationPresetsKey),
                  let presets = try? JSONDecoder().decode([TranslationPreset].self, from: data) else {
                return []
            }
            return presets
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: Self.translationPresetsKey)
            }
        }
    }

    var debounce: TranslationDebounce {
        get {
            TranslationDebounce(rawValue: defaults.string(forKey: Self.debounceKey) ?? "") ?? .balanced
        }
        set {
            defaults.set(newValue.rawValue, forKey: Self.debounceKey)
        }
    }

    // MARK: - 输入与显示

    var autoReadSelection: Bool {
        get { bool(Self.autoReadSelectionKey, fallback: true) }
        set { defaults.set(newValue, forKey: Self.autoReadSelectionKey) }
    }

    var pasteInstantTranslate: Bool {
        get { bool(Self.pasteInstantTranslateKey, fallback: true) }
        set { defaults.set(newValue, forKey: Self.pasteInstantTranslateKey) }
    }

    var showKeyboardHints: Bool {
        get { bool(Self.showKeyboardHintsKey, fallback: true) }
        set { defaults.set(newValue, forKey: Self.showKeyboardHintsKey) }
    }

    var showDictionary: Bool {
        get { bool(Self.showDictionaryKey, fallback: true) }
        set { defaults.set(newValue, forKey: Self.showDictionaryKey) }
    }

    var textSize: TranslationTextSize {
        get {
            TranslationTextSize(rawValue: defaults.string(forKey: Self.textSizeKey) ?? "") ?? .standard
        }
        set {
            defaults.set(newValue.rawValue, forKey: Self.textSizeKey)
        }
    }

    // MARK: - 外观

    var appearance: AppAppearance {
        get {
            AppAppearance(rawValue: defaults.string(forKey: Self.appearanceKey) ?? "") ?? .system
        }
        set {
            defaults.set(newValue.rawValue, forKey: Self.appearanceKey)
        }
    }

    // MARK: - 热键

    var hotkey: HotkeyConfig {
        get {
            guard defaults.object(forKey: Self.hotkeyKeyCodeKey) != nil,
                  defaults.object(forKey: Self.hotkeyModifiersKey) != nil else {
                return .default
            }
            return HotkeyConfig(
                keyCode: UInt32(truncatingIfNeeded: defaults.integer(forKey: Self.hotkeyKeyCodeKey)),
                modifiers: UInt32(truncatingIfNeeded: defaults.integer(forKey: Self.hotkeyModifiersKey))
            )
        }
        set {
            defaults.set(Int(newValue.keyCode), forKey: Self.hotkeyKeyCodeKey)
            defaults.set(Int(newValue.modifiers), forKey: Self.hotkeyModifiersKey)
        }
    }

    // MARK: - 重置

    /// 恢复所有可配置项（不改变登录项等系统状态）。
    func reset() {
        for key in Self.allKeys {
            defaults.removeObject(forKey: key)
        }
    }

    private func bool(_ key: String, fallback: Bool) -> Bool {
        defaults.object(forKey: key) as? Bool ?? fallback
    }
}

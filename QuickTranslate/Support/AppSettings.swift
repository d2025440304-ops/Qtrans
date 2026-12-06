import AppKit
import Foundation

/// 翻译方向（Phase 7 / ADR-003）。
enum TranslationDirection: String, CaseIterable, Sendable {
    case auto
    case toEnglish
    case toChinese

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
    static let defaultDirectionKey = "defaultTranslationDirection"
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
        defaultDirectionKey, appearanceKey, autoReadSelectionKey,
        pasteInstantTranslateKey, showKeyboardHintsKey, showDictionaryKey,
        textSizeKey, debounceKey, hotkeyKeyCodeKey, hotkeyModifiersKey,
    ]

    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: - 翻译

    var defaultDirection: TranslationDirection {
        get {
            TranslationDirection(rawValue: defaults.string(forKey: Self.defaultDirectionKey) ?? "") ?? .auto
        }
        set {
            defaults.set(newValue.rawValue, forKey: Self.defaultDirectionKey)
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

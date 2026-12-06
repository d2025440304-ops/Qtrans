import AppKit
import Foundation
import SwiftUI
import Testing
@testable import QuickTranslate

/// 设置模型与热键配置的纯逻辑测试。
struct AppSettingsTests {
    @Test("未设置时使用默认值")
    func defaults() throws {
        let settings = try makeSettings()

        #expect(settings.appearance == .system)
        #expect(settings.autoReadSelection)
        #expect(settings.pasteInstantTranslate)
        #expect(settings.showKeyboardHints)
        #expect(settings.showDictionary)
        #expect(settings.textSize == .standard)
        #expect(settings.debounce == .balanced)
        #expect(settings.defaultDirection == .auto)
        #expect(settings.hotkey == .default)
    }

    @Test("所有设置项持久化往返")
    func roundTrip() throws {
        var settings = try makeSettings()
        settings.appearance = .dark
        settings.autoReadSelection = false
        settings.pasteInstantTranslate = false
        settings.showKeyboardHints = false
        settings.showDictionary = false
        settings.textSize = .large
        settings.debounce = .fast
        settings.defaultDirection = .toEnglish
        settings.hotkey = HotkeyConfig(keyCode: 0x0C, modifiers: 0x0800 | 0x0100)

        #expect(settings.appearance == .dark)
        #expect(!settings.autoReadSelection)
        #expect(!settings.pasteInstantTranslate)
        #expect(!settings.showKeyboardHints)
        #expect(!settings.showDictionary)
        #expect(settings.textSize == .large)
        #expect(settings.debounce == .fast)
        #expect(settings.defaultDirection == .toEnglish)
        #expect(settings.hotkey.description == "⌥⌘Q")
    }

    @Test("恢复默认清空全部配置")
    func reset() throws {
        var settings = try makeSettings()
        settings.appearance = .dark
        settings.textSize = .compact
        settings.hotkey = HotkeyConfig(keyCode: 0x0C, modifiers: 0x0100)
        settings.reset()

        #expect(settings.appearance == .system)
        #expect(settings.textSize == .standard)
        #expect(settings.hotkey == .default)
    }

    @Test("热键展示与修饰键映射")
    func hotkeyDescriptionAndModifiers() throws {
        #expect(HotkeyConfig.default.description == "⌃⌘M")
        #expect(HotkeyConfig.carbonModifiers(from: [.command, .shift]) == 0x0300)
        #expect(HotkeyConfig.carbonModifiers(from: [.command, .option, .control, .shift]) == 0x1B00)
        #expect(HotkeyConfig.carbonModifiers(from: []) == 0)
        #expect(HotkeyConfig(keyCode: 0, modifiers: 0x0100).isValid)
        #expect(!HotkeyConfig(keyCode: 0x0C, modifiers: 0).isValid)

        let event = try #require(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [.command, .shift],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "j",
            charactersIgnoringModifiers: "j",
            isARepeat: false,
            keyCode: 38
        ))
        let config = try #require(HotkeyConfig(event: event))
        #expect(config.keyCode == 38)
        #expect(config.modifiers == 0x0300)
        #expect(config.description == "⇧⌘J")
    }

    @Test("外观模式映射到 AppKit")
    @MainActor
    func appearanceMapping() {
        #expect(AppAppearance.system.nsAppearance == nil)
        #expect(AppAppearance.light.nsAppearance?.name == .aqua)
        #expect(AppAppearance.dark.nsAppearance?.name == .darkAqua)
    }

    @Test("设置窗口可构建并布局")
    @MainActor
    func settingsViewBuilds() {
        let context = AppContext()
        let host = NSHostingView(rootView: SettingsView().environmentObject(context))
        host.frame = NSRect(x: 0, y: 0, width: 580, height: 460)
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.width > 0)
    }

    @Test("缓存清空后退化为零")
    func cacheClear() {
        let cache = TranslationCache()
        cache.set("a", value: "1")
        cache.set("b", value: "2")
        #expect(cache.count == 2)
        cache.clear()
        #expect(cache.count == 0)
        #expect(cache.get("a") == nil)
    }

    private func makeSettings() throws -> AppSettings {
        let suite = "QuickTranslateTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        return AppSettings(defaults: defaults)
    }
}

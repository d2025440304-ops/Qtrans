import Carbon.HIToolbox
import Foundation
import Testing
@testable import QuickTranslate

/// Phase 1：全局热键与窗口管理器测试。
///
/// 注意：测试 host 是 QuickTranslate.app，应用启动时会注册默认热键
/// Cmd+Shift+T，因此测试使用**独立的键位**（Cmd+Shift+J，kVK_ANSI_J）
/// 避免与宿主 app 的热键冲突（`eventHotKeyExistsErr`）。
@MainActor
struct GlobalHotkeyManagerTests {
    /// Cmd+Shift+J：测试专用，不与应用默认热键冲突。
    private let testKeyCode: UInt32 = 0x26 // kVK_ANSI_J
    private let testModifiers: UInt32 = 0x0100 | 0x0200 // cmdKey | shiftKey

    @Test("热键注册成功")
    func hotkeyRegisters() throws {
        let manager = GlobalHotkeyManager(keyCode: testKeyCode, modifiers: testModifiers) {}
        try #require(manager.register() as Void)
        manager.unregister()
    }

    @Test("同一热键可注销后重新注册")
    func reregisterAfterUnregister() throws {
        let manager = GlobalHotkeyManager(keyCode: testKeyCode, modifiers: testModifiers) {}
        try manager.register()
        manager.unregister()
        try manager.register()
        manager.unregister()
    }
}

@MainActor
struct WindowManagerTests {
    @Test("show 创建窗口并可见，且复用同一面板实例")
    func showCreatesAndReusesPanel() {
        let manager = WindowManager()
        #expect(manager.isVisible == false)
        manager.show()
        #expect(manager.isVisible == true)
        let first = manager.panel
        manager.hide()
        manager.show()
        #expect(manager.panel === first)
        manager.hide()
    }

    @Test("toggle 在显示/隐藏间切换")
    func toggleTogglesVisibility() {
        let manager = WindowManager()
        manager.toggle()
        #expect(manager.isVisible == true)
        manager.toggle()
        #expect(manager.isVisible == false)
    }
}

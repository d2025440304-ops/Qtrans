import Foundation
import Testing
@testable import QuickTranslate

/// Phase 0 冒烟测试：验证应用壳配置正确。
struct QuickTranslateAppTests {
    @Test("应用为菜单栏应用（LSUIElement），不显示 Dock 图标")
    func appIsMenuBarApp() {
        let value = Bundle.main.object(forInfoDictionaryKey: "LSUIElement")
        #expect((value as? Bool) == true)
    }

    @Test("Bundle identifier 符合预期")
    func bundleIdentifier() {
        #expect(Bundle.main.bundleIdentifier == "com.dai.quicktranslate")
    }
}

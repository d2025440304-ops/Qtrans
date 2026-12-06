import AppKit

/// 打开 SwiftUI `Settings` 场景。
///
/// 翻译面板由 `NSHostingView` 托管，不在 Scene 图里，`SettingsLink`
/// 取不到 `openSettings` 环境动作。SwiftUI 在应用菜单里为 Settings
/// 场景安装了「设置…」菜单项，直接触发它；`showSettingsWindow:` 选择器
/// 虽然返回 true，但在无主窗口的菜单栏应用里不会创建窗口。
enum SettingsWindow {
    @MainActor
    static func open() {
        NSApp.activate()
        if performMenuItem() {
            return
        }
        if NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil) {
            return
        }
        NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil)
    }

    @MainActor
    private static func performMenuItem() -> Bool {
        guard let menu = NSApp.mainMenu else { return false }
        for top in menu.items {
            for item in top.submenu?.items ?? [] {
                guard item.keyEquivalent == ",",
                      item.keyEquivalentModifierMask == .command,
                      let action = item.action else {
                    continue
                }
                return NSApp.sendAction(action, to: item.target, from: item)
            }
        }
        return false
    }
}

import SwiftUI

/// App 入口。
///
/// QuickTranslate 是常驻菜单栏应用（LSUIElement），核心体验是
/// 「全局快捷键 -> 翻译窗口立即出现」。
/// 组件在启动阶段预初始化（PERFORMANCE.md §4），不要等热键触发后再创建。
@main
struct QuickTranslateApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("QuickTranslate", systemImage: "character.book.closed") {
            MenuBarView()
                .environmentObject(appDelegate.appContext)
        }

        // 设置窗口（Phase 7）：从菜单栏「设置…」打开。
        Settings {
            SettingsView()
                .environmentObject(appDelegate.appContext)
        }
    }
}

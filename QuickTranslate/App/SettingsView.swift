import SwiftUI

/// 设置窗口：分页展示通用、翻译、外观、快捷键、隐私与关于。
///
/// 所有可配置项通过 `AppStorage` 直连 UserDefaults，运行时在使用点读取，
/// 修改即时生效；外观通过 `NSApp.appearance` 同步到设置窗口与翻译面板。
struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("通用", systemImage: "gearshape") }
            TranslationSettingsView()
                .tabItem { Label("翻译", systemImage: "character.bubble") }
            AppearanceSettingsView()
                .tabItem { Label("外观", systemImage: "circle.lefthalf.filled") }
            ShortcutSettingsView()
                .tabItem { Label("快捷键", systemImage: "command") }
            PrivacySettingsView()
                .tabItem { Label("隐私", systemImage: "lock.shield") }
            AboutSettingsView()
                .tabItem { Label("关于", systemImage: "info.circle") }
        }
        .frame(width: 580, height: 560)
    }
}

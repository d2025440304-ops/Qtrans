import SwiftUI

/// 菜单栏下拉菜单。
struct MenuBarView: View {
    @EnvironmentObject private var appContext: AppContext
    @AppStorage(AppSettings.defaultDirectionKey) private var defaultDirection: TranslationDirection = .auto

    var body: some View {
        if appContext.hotkeyError != nil {
            Label("快捷键 \(AppDefaults.Hotkey.description) 冲突，正在重试…", systemImage: "exclamationmark.triangle.fill")
            Divider()
        }

        if appContext.hotkeyError == nil {
            Button("打开翻译窗口") {
                appContext.windowManager.show()
            }
            .keyboardShortcut("m", modifiers: [.control, .command])
        } else {
            Button("打开翻译窗口") {
                appContext.windowManager.show()
            }
        }

        Picker("默认方向", selection: $defaultDirection) {
            ForEach(TranslationDirection.allCases, id: \.self) { direction in
                Text(direction.displayName).tag(direction)
            }
        }

        Divider()

        // SettingsLink 打开 App Scene 的设置窗口；菜单交互本身会激活应用，
        // 设置窗口可正常获得焦点（LSUIElement 应用无常规前台窗口）。
        SettingsLink {
            Text("设置…")
        }
        .keyboardShortcut(",")

        Button("退出 QuickTranslate") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}

import SwiftUI

/// 菜单栏下拉菜单。
struct MenuBarView: View {
    @EnvironmentObject private var appContext: AppContext

    var body: some View {
        if let hotkeyError = appContext.hotkeyError {
            Label {
                Text(hotkeyError)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
            }
            .padding(.vertical, 2)
        }

        Button(appContext.hotkeyError == nil ? "翻译窗口  \(AppDefaults.Hotkey.description)" : "翻译窗口") {
            appContext.windowManager.show()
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

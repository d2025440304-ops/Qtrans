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

        Button("退出 QuickTranslate") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}

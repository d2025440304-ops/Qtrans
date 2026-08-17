import SwiftUI

/// 菜单栏下拉菜单。
struct MenuBarView: View {
    @EnvironmentObject private var appContext: AppContext

    var body: some View {
        Button("翻译窗口  \(AppDefaults.Hotkey.description)") {
            appContext.windowManager.show()
        }

        Divider()

        Button("退出 QuickTranslate") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}

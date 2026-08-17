import SwiftUI

/// 菜单栏下拉菜单。
struct MenuBarView: View {
    var body: some View {
        Button("退出 QuickTranslate") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}

import SwiftUI

/// 关于：版本信息、链接与恢复默认设置。
struct AboutSettingsView: View {
    @EnvironmentObject private var appContext: AppContext
    @State private var showResetConfirmation = false

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "character.book.closed.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(.tint)
                        .frame(width: 44)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("QuickTranslate")
                            .font(.title3.weight(.semibold))
                        Text("macOS 原生即时翻译")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)

                LabeledContent("版本") {
                    Text("\(version) (\(build))")
                        .foregroundStyle(.secondary)
                }
                LabeledContent("Bundle ID") {
                    Text(Bundle.main.bundleIdentifier ?? "-")
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            } header: {
                Text("关于")
            }

            Section {
                if let homepage = URL(string: "https://github.com/d2025440304-ops/QuickTrans_macOS") {
                    Link("项目主页", destination: homepage)
                }
                if let readme = URL(string: "https://github.com/d2025440304-ops/QuickTrans_macOS#readme") {
                    Link("使用说明", destination: readme)
                }
            } header: {
                Text("链接")
            }

            Section {
                Button("恢复默认设置…", role: .destructive) {
                    showResetConfirmation = true
                }
            } footer: {
                SettingsHint(text: "恢复翻译方向、外观、输入行为、文字大小、防抖与快捷键；登录项和 API Key 不受影响。")
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("恢复默认设置？", isPresented: $showResetConfirmation, titleVisibility: .visible) {
            Button("恢复默认", role: .destructive) {
                AppSettings().reset()
                AppSettings().appearance.apply()
                appContext.resetHotkey()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("该操作会覆盖当前个性化配置，但不会删除 API Key 或关闭登录启动。")
        }
    }

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    private var build: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }
}

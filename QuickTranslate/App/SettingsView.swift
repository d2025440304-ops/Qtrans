import SwiftUI

/// 设置窗口（Phase 7）：默认翻译方向、热键状态、隐私说明。
///
/// 方向选项通过 `@AppStorage` 直连 UserDefaults，翻译窗口每次唤起
/// 读取一次（`applyDefaultDirection`），设置变更即时生效，无需重启。
struct SettingsView: View {
    @EnvironmentObject private var appContext: AppContext
    @AppStorage(AppSettings.defaultDirectionKey) private var defaultDirection: TranslationDirection = .auto

    var body: some View {
        Form {
            Section("翻译") {
                Picker("默认方向", selection: $defaultDirection) {
                    ForEach(TranslationDirection.allCases, id: \.self) { direction in
                        Text(direction.displayName).tag(direction)
                    }
                }
                .pickerStyle(.radioGroup)
                Text("面板内仍可临时切换方向，仅当轮生效；再次唤起翻译窗口时恢复为此默认。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("热键") {
                HStack {
                    Text("唤起翻译窗口")
                    Spacer()
                    Text(AppDefaults.Hotkey.description)
                        .font(.system(.body, design: .monospaced).weight(.semibold))
                        .foregroundStyle(.primary)
                }
                if let hotkeyError = appContext.hotkeyError {
                    Label {
                        Text(hotkeyError)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                    }
                    .foregroundStyle(.orange)
                } else {
                    Label("工作正常", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
                Text("与其他应用的快捷键冲突时，QuickTranslate 会每 5 秒自动重试注册，冲突解除后无需重启即恢复。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("隐私") {
                Label {
                    Text("待翻译文本将发送至在线翻译服务（Google 免费端点等，与官方 API 等价）。请避免翻译包含密码、密钥、个人身份信息的敏感内容。")
                } icon: {
                    Image(systemName: "lock.shield")
                }
                .font(.callout)
                Text("原文与译文不写入日志、不落盘（缓存仅存内存）；API Key 仅存 Keychain。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 420)
    }
}

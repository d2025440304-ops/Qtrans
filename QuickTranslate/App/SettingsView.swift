import AppKit
import SwiftUI

/// 设置窗口（Phase 7）：默认翻译方向、快捷键状态、选中文字权限与隐私说明。
///
/// 方向选项通过 `@AppStorage` 直连 UserDefaults，翻译窗口每次唤起
/// 读取一次（`applyDefaultDirection`），设置变更即时生效，无需重启。
struct SettingsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var appContext: AppContext
    @AppStorage(AppSettings.defaultDirectionKey) private var defaultDirection: TranslationDirection = .auto
    @State private var accessibilityGranted = SelectionReader.isAccessibilityGranted
    @State private var launchAtLogin = LoginItemManager.isEnabled
    @State private var apiKey = ""
    @State private var keyStatus: String?

    var body: some View {
        Form {
            Section {
                Picker("默认方向", selection: $defaultDirection) {
                    ForEach(TranslationDirection.allCases, id: \.self) { direction in
                        Text(direction.displayName).tag(direction)
                    }
                }
                .pickerStyle(.radioGroup)
            } header: {
                Text("翻译")
            } footer: {
                Text("在翻译面板中按 ⌘L 或点击方向标签可临时切换，仅对本次会话生效；下次唤起翻译窗口时恢复此处默认。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent("唤起翻译窗口") {
                    Text(AppDefaults.Hotkey.description)
                        .font(.system(.callout, design: .rounded).weight(.medium))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06),
                            in: RoundedRectangle(cornerRadius: 6)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.5)
                        )
                        .accessibilityLabel("快捷键 \(AppDefaults.Hotkey.description)")
                }

                LabeledContent("注册状态") {
                    if appContext.hotkeyError == nil {
                        Label("正常", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Label("冲突，正在重试", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }

                if let hotkeyError = appContext.hotkeyError {
                    Text(hotkeyError)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("快捷键")
            } footer: {
                Text("若与其他应用的快捷键冲突，QuickTranslate 会每 5 秒自动重试注册，冲突解除后无需重启即可恢复。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent("辅助功能") {
                    if accessibilityGranted {
                        Label("已授权", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Label("未授权", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }

                HStack(spacing: 10) {
                    if !accessibilityGranted {
                        Button("打开系统设置授权…") {
                            SelectionReader.requestAccessibility()
                            openAccessibilitySettings()
                        }
                    }
                    Button("重新检查") {
                        accessibilityGranted = SelectionReader.isAccessibilityGranted
                    }
                }
            } header: {
                Text("选中文字")
            } footer: {
                Text("授权后按 ⌃⌘M 会读取其他应用中选中的文字并自动翻译，且不会改动剪贴板；未授权时仍可手动输入或粘贴。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("登录时启动", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        Task.detached {
                            await LoginItemManager.setEnabled(enabled)
                        }
                    }

                LabeledContent("LDFY API Key（可选）") {
                    HStack(spacing: 8) {
                        SecureField("粘贴 API Key", text: $apiKey)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 220)
                        Button("保存") { saveAPIKey() }
                            .disabled(apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Button("清除") {
                            KeychainStore.delete(.ldfyAPIKey)
                            keyStatus = "已清除"
                        }
                    }
                }

                if let keyStatus {
                    Text(keyStatus)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("启动与密钥")
            } footer: {
                Text("API Key 仅保存在系统 Keychain，用于可选的 LDFY 端点；不填写时使用免费的 Google / MyMemory 端点。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                privacyRow(
                    systemImage: "network",
                    title: "在线翻译服务",
                    detail: "待翻译文本将发送至在线翻译服务（默认使用 Google 在线翻译及备用服务）。请避免输入密码、密钥或个人身份信息等敏感内容。"
                )

                privacyRow(
                    systemImage: "lock.shield",
                    title: "本地数据保护",
                    detail: "原文与译文不会写入日志或本地磁盘（缓存仅存内存）；API Key 仅存于系统 Keychain。"
                )
            } header: {
                Text("隐私")
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 460, idealWidth: 480, minHeight: 400, idealHeight: 460)
        .onAppear {
            accessibilityGranted = SelectionReader.isAccessibilityGranted
            launchAtLogin = LoginItemManager.isEnabled
        }
    }

    private func saveAPIKey() {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            try KeychainStore.save(trimmed, for: .ldfyAPIKey)
            apiKey = ""
            keyStatus = "已保存到 Keychain"
        } catch {
            keyStatus = "保存失败，请稍后重试"
        }
    }

    /// 打开系统设置的辅助功能面板，用户手动勾选本应用。
    private func openAccessibilitySettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        ) else { return }
        NSWorkspace.shared.open(url)
    }

    private func privacyRow(systemImage: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .frame(width: 18, alignment: .center)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.primary)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 2)
    }
}

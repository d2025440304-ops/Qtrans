import SwiftUI

/// 隐私：可选 API Key 与数据流向说明。
struct PrivacySettingsView: View {
    @State private var apiKey = ""
    @State private var keyStatus: String?

    var body: some View {
        Form {
            Section {
                HStack(spacing: 8) {
                    SecureField("粘贴 LDFY API Key", text: $apiKey)
                        .textFieldStyle(.roundedBorder)
                    Button("保存") { saveAPIKey() }
                        .disabled(apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button("清除") {
                        KeychainStore.delete(.ldfyAPIKey)
                        keyStatus = "已从 Keychain 清除"
                    }
                }

                if let keyStatus {
                    Text(keyStatus)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("可选密钥")
            } footer: {
                SettingsHint(text: "Key 仅保存在系统 Keychain，不上传、不写日志。不填写时使用免费的 Google / MyMemory 端点。")
            }

            Section {
                PrivacyRow(
                    systemImage: "network",
                    title: "在线翻译服务",
                    detail: "待翻译文本会发送至所选在线翻译服务。请避免输入密码、密钥或个人身份信息等敏感内容。"
                )

                PrivacyRow(
                    systemImage: "lock.shield",
                    title: "本地数据保护",
                    detail: "原文与译文不会写入日志或磁盘；翻译缓存仅存于内存，API Key 仅存于 Keychain。"
                )

                PrivacyRow(
                    systemImage: "text.cursor",
                    title: "选中文字",
                    detail: "仅在按下全局快捷键时读取当前焦点元素的选中文字，不模拟复制、不改动剪贴板。"
                )
            } header: {
                Text("数据流向")
            }
        }
        .formStyle(.grouped)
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
}

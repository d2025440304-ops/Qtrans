import AppKit
import SwiftUI

/// 通用：输入行为、辅助功能、启动与缓存。
struct GeneralSettingsView: View {
    @EnvironmentObject private var appContext: AppContext

    @AppStorage(AppSettings.autoReadSelectionKey) private var autoReadSelection = true
    @AppStorage(AppSettings.pasteInstantTranslateKey) private var pasteInstantTranslate = true
    @AppStorage(AppSettings.showKeyboardHintsKey) private var showKeyboardHints = true

    @State private var launchAtLogin = LoginItemManager.isEnabled
    @State private var accessibilityGranted = SelectionReader.isAccessibilityGranted
    /// 最近一次授权检查的结果说明（无操作时不显示）。
    @State private var accessibilityFeedback: String?
    @State private var cacheCount = 0

    var body: some View {
        Form {
            Section {
                Toggle("自动读取选中文字", isOn: $autoReadSelection)
                Toggle("粘贴后立即翻译", isOn: $pasteInstantTranslate)
                Toggle("显示底部快捷键提示", isOn: $showKeyboardHints)
            } header: {
                Text("输入")
            } footer: {
                SettingsHint(text: "自动读取需要辅助功能权限，且不会改动剪贴板；粘贴即译会跳过输入防抖。")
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
                            // 系统弹窗授权后状态可能当场变化；稍后再查一次，省得用户来回点。
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                                recheckAccessibility()
                            }
                        }
                    }
                    Button("重新检查") {
                        recheckAccessibility()
                    }
                }

                if let accessibilityFeedback {
                    Text(accessibilityFeedback)
                        .font(.footnote)
                        .foregroundStyle(accessibilityGranted ? Color.green : Color.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("选中文字权限")
            } footer: {
                SettingsHint(text: "授权后按全局快捷键会读取其他应用中选中的文字；未授权时仍可手动输入或粘贴。本应用已用本地固定证书签名，覆盖安装后授权持续有效；若列表里有多个同名条目，只需打开当前运行这一份（/Applications/QuickTranslate.app）的开关。")
            }

            Section {
                Toggle("登录时启动", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        Task.detached {
                            await LoginItemManager.setEnabled(enabled)
                        }
                    }
            } header: {
                Text("启动")
            } footer: {
                SettingsHint(text: "登录后静默常驻菜单栏，保证全局快捷键随时可用。")
            }

            Section {
                LabeledContent("已缓存") {
                    Text("\(cacheCount) 条")
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 10) {
                    Button("清空翻译缓存") {
                        appContext.translationService.clearCache()
                        cacheCount = appContext.translationService.cacheEntryCount
                    }
                    Button("刷新") {
                        cacheCount = appContext.translationService.cacheEntryCount
                    }
                }
            } header: {
                Text("缓存")
            } footer: {
                SettingsHint(text: "缓存仅存于内存，退出应用自动清空；相同原文再次翻译不再走网络。")
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: refresh)
        // 从系统设置回来（用户刚在那边拨开关）应用重新激活时自动复查，不依赖手点「重新检查」。
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refresh()
        }
    }

    /// 重新读取辅助功能授权状态，并把结果明确显示出来（查不到时点名最可能的原因）。
    private func recheckAccessibility() {
        accessibilityGranted = SelectionReader.isAccessibilityGranted
        accessibilityFeedback = accessibilityGranted
            ? "已检测到授权。"
            : "仍未检测到授权。如果刚在系统设置里打开过开关，请确认列表中的 QuickTranslate 是当前运行的这一份（/Applications/QuickTranslate.app）。"
    }

    private func refresh() {
        launchAtLogin = LoginItemManager.isEnabled
        accessibilityGranted = SelectionReader.isAccessibilityGranted
        cacheCount = appContext.translationService.cacheEntryCount
    }

    private func openAccessibilitySettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        ) else { return }
        NSWorkspace.shared.open(url)
    }
}

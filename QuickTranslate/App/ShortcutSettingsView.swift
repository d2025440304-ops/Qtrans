import AppKit
import SwiftUI

/// 快捷键：录制全局热键、查看注册状态、恢复默认。
struct ShortcutSettingsView: View {
    @EnvironmentObject private var appContext: AppContext

    @State private var currentHotkey = AppSettings().hotkey
    @State private var isRecording = false
    @State private var monitor: Any?

    var body: some View {
        Form {
            Section {
                LabeledContent("当前快捷键") {
                    ShortcutBadge(text: currentHotkey.description)
                }

                LabeledContent("注册状态") {
                    if appContext.hotkeyError == nil {
                        Label("生效中", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Label("冲突，正在重试", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }

                HStack(spacing: 10) {
                    Button(isRecording ? "按下组合键…" : "录制新快捷键") {
                        if isRecording {
                            stopRecording()
                        } else {
                            startRecording()
                        }
                    }

                    Button("恢复默认 \(HotkeyConfig.default.description)") {
                        appContext.resetHotkey()
                        currentHotkey = AppSettings().hotkey
                        stopRecording()
                    }
                }

                if isRecording {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        Text("请按下包含 ⌘ / ⌃ / ⌥ / ⇧ 的组合键，Esc 取消。")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }

                if let error = appContext.hotkeyError {
                    Text(error)
                        .font(.callout)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("全局快捷键")
            } footer: {
                SettingsHint(text: "快捷键保存在本地。注册失败时会保留原快捷键，并每 5 秒重试；与系统或其他应用冲突时请换一个组合。")
            }

            Section {
                LabeledContent("键盘操作") {
                    Text("↩ 翻译 · ⇧↩ 换行 · ⌘C 复制 · ⌘L 方向 · Esc 关闭")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("面板内快捷键")
            }
        }
        .formStyle(.grouped)
        .onAppear {
            currentHotkey = AppSettings().hotkey
        }
        .onDisappear {
            stopRecording()
        }
    }

    private func startRecording() {
        stopRecording()
        // 暂停全局热键：Carbon 热键会先于本地事件监听截获组合键。
        appContext.suspendHotkey()
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {
                stopRecording(restoreHotkey: true)
                return nil
            }
            guard let config = HotkeyConfig(event: event) else {
                NSSound.beep()
                return nil
            }
            stopRecording(restoreHotkey: false)
            appContext.updateHotkey(config)
            currentHotkey = AppSettings().hotkey
            return nil
        }
    }

    /// 结束录制。`restoreHotkey` 为 false 时由调用方负责注册新热键。
    private func stopRecording(restoreHotkey: Bool = true) {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        isRecording = false
        if restoreHotkey {
            appContext.resumeHotkey()
        }
    }
}

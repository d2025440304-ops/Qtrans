import AppKit
import SwiftUI

/// 外观：跟随系统 / 浅色 / 深色，以及翻译面板文字大小。
struct AppearanceSettingsView: View {
    @AppStorage(AppSettings.appearanceKey)
    private var appearance: AppAppearance = .system
    @AppStorage(AppSettings.textSizeKey)
    private var textSize: TranslationTextSize = .standard

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    ForEach(AppAppearance.allCases) { mode in
                        appearanceCard(mode)
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("外观模式")
            } footer: {
                SettingsHint(text: "“跟随系统”随 macOS 自动切换；选择浅色或深色会同时应用到设置窗口、菜单与翻译面板。")
            }

            Section {
                Picker("文字大小", selection: $textSize) {
                    ForEach(TranslationTextSize.allCases) { size in
                        Text(size.displayName).tag(size)
                    }
                }
                .pickerStyle(.segmented)

                HStack(alignment: .firstTextBaseline) {
                    Text("What is virtual memory?")
                        .font(.system(size: textSize.inputFontSize))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 12)
                    Text("什么是虚拟内存？")
                        .font(.system(size: textSize.outputFontSize, weight: .medium))
                        .foregroundStyle(.primary)
                }
                .padding(12)
                .background(
                    Color.primary.opacity(0.04),
                    in: RoundedRectangle(cornerRadius: 10)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 0.5)
                )
            } header: {
                Text("翻译面板")
            } footer: {
                SettingsHint(text: "只影响翻译面板的原文与译文；窗口尺寸与分栏比例会在下次唤起时保持。")
            }
        }
        .formStyle(.grouped)
        .onChange(of: appearance) { _, newValue in
            newValue.apply()
        }
    }

    private func appearanceCard(_ mode: AppAppearance) -> some View {
        let selected = appearance == mode
        return Button {
            appearance = mode
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(cardBackground(for: mode))

                    VStack(alignment: .leading, spacing: 5) {
                        Capsule()
                            .fill(cardForeground(for: mode).opacity(0.75))
                            .frame(width: 44, height: 6)
                        Capsule()
                            .fill(cardForeground(for: mode).opacity(0.35))
                            .frame(width: 62, height: 4)
                        Capsule()
                            .fill(cardForeground(for: mode).opacity(0.35))
                            .frame(width: 36, height: 4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                }
                .frame(height: 68)
                .overlay(
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(
                            selected ? Color.accentColor : Color(nsColor: .separatorColor),
                            lineWidth: selected ? 2 : 0.5
                        )
                )

                Label(mode.displayName, systemImage: mode.symbolName)
                    .font(.caption)
                    .foregroundStyle(selected ? .primary : .secondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("外观：\(mode.displayName)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func cardBackground(for mode: AppAppearance) -> Color {
        switch mode {
        case .system: Color(nsColor: .windowBackgroundColor)
        case .light: .white
        case .dark: Color(white: 0.13)
        }
    }

    private func cardForeground(for mode: AppAppearance) -> Color {
        switch mode {
        case .system: .secondary
        case .light: .black
        case .dark: .white
        }
    }
}

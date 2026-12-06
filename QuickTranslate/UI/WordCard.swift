import SwiftUI

/// 单词词典卡片（PRODUCT.md 场景 C）：顶部对齐音标与朗读，下方按词性左对齐分组释义。
struct WordCard: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var isSpeakHovered = false

    let entry: DictionaryEntry
    let onSpeak: () -> Void

    var body: some View {
        let formattedPhonetic = entry.phonetic.map(DirectionCycle.formattedPhonetic) ?? ""

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                if !formattedPhonetic.isEmpty {
                    Text(formattedPhonetic)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                } else {
                    Text("常见释义")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                Button(action: onSpeak) {
                    HStack(spacing: 4) {
                        Image(systemName: "speaker.wave.2")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("朗读")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(isSpeakHovered ? .primary : .secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        PanelSurface.controlFill(colorScheme: colorScheme, hovered: isSpeakHovered),
                        in: Capsule()
                    )
                    .overlay(
                        Capsule().stroke(PanelSurface.border(colorScheme: colorScheme), lineWidth: 0.5)
                    )
                }
                .buttonStyle(.plain)
                .onHover { isSpeakHovered = $0 }
                .help("朗读译文（系统语音）")
                .accessibilityLabel("朗读译文")
            }

            if !entry.senses.isEmpty {
                Rectangle()
                    .fill(PanelSurface.hairline(active: false))
                    .frame(height: 0.5)

                VStack(alignment: .leading, spacing: 7) {
                    ForEach(entry.senses.indices, id: \.self) { index in
                        let sense = entry.senses[index]
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(sense.partOfSpeech)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                                .frame(minWidth: 44)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.06),
                                    in: RoundedRectangle(cornerRadius: 5)
                                )
                                .fixedSize()

                            Text(sense.meanings.prefix(5).joined(separator: "；"))
                                .font(.system(size: 13.5, weight: .regular))
                                .lineSpacing(3)
                                .foregroundStyle(.primary.opacity(0.92))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
    }
}

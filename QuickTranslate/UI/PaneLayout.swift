import AppKit
import SwiftUI

/// 翻译面板可拖拽分栏的纯几何与比例记忆模型。
///
/// 职责：
/// - 在 2 栏（原文/译文）与 3 栏（原文/译文/词典）之间按比例分配高度；
/// - 严格保证各栏总高度等于 `usableHeight`，小窗口时等比收敛不溢出；
/// - 将用户拖拽后的比例持久化到 `UserDefaults`，异常值自动回退默认比例。
struct PaneLayout: Sendable, Equatable {
    static let sourceFractionKey = "paneLayout.sourceFraction"
    static let translationFractionKey = "paneLayout.translationFraction"
    /// 左右布局下译文栏（左）的宽度比例，独立于上下布局的高度比例持久化。
    static let horizontalTranslationFractionKey = "paneLayout.horizontalTranslationFraction"

    static let defaultSourceFraction: Double = 0.38
    static let defaultTranslationFraction: Double = 0.36
    static let defaultHorizontalTranslationFraction: Double = 0.5

    static let minSourceHeight: CGFloat = 76
    static let minTranslationHeight: CGFloat = 76
    static let minDictionaryHeight: CGFloat = 72
    static let minSourceWidth: CGFloat = 160
    static let minTranslationWidth: CGFloat = 160
    static let dividerHeight: CGFloat = 14

    struct Heights: Sendable, Equatable {
        let source: CGFloat
        let translation: CGFloat
        let dictionary: CGFloat
    }

    /// 过滤 NaN / 无限大 / 越界值，避免外部手改 plist 导致布局异常。
    static func sanitizedFraction(_ value: Double, fallback: Double) -> Double {
        guard value.isFinite, value > 0.05, value < 0.95 else {
            return fallback
        }
        return value
    }

    /// 计算各分栏实际渲染高度。
    ///
    /// - 保证 `source + translation + dictionary == max(usableHeight, 0)`（误差在浮点精度内）。
    /// - 当窗口极矮导致最小高度之和超过 `usableHeight` 时，按最小高度比例均匀缩放，避免视图溢出。
    static func resolveHeights(
        usableHeight: CGFloat,
        hasDictionary: Bool,
        sourceFraction: Double,
        translationFraction: Double
    ) -> Heights {
        let total = max(usableHeight, 0)
        guard total > 0 else {
            return Heights(source: 0, translation: 0, dictionary: 0)
        }

        let safeSource = CGFloat(sanitizedFraction(sourceFraction, fallback: defaultSourceFraction))
        let safeTranslation = CGFloat(sanitizedFraction(translationFraction, fallback: defaultTranslationFraction))

        if !hasDictionary {
            let minSum = minSourceHeight + minTranslationHeight
            if total <= minSum {
                let scale = total / minSum
                let source = minSourceHeight * scale
                return Heights(source: source, translation: total - source, dictionary: 0)
            }
            let maxSource = total - minTranslationHeight
            let source = clamp(safeSource * total, min: minSourceHeight, max: maxSource)
            return Heights(source: source, translation: total - source, dictionary: 0)
        }

        let minSum = minSourceHeight + minTranslationHeight + minDictionaryHeight
        if total <= minSum {
            let scale = total / minSum
            let source = minSourceHeight * scale
            let translation = minTranslationHeight * scale
            return Heights(source: source, translation: translation, dictionary: total - source - translation)
        }

        let maxSource = total - minTranslationHeight - minDictionaryHeight
        let source = clamp(safeSource * total, min: minSourceHeight, max: maxSource)

        let remainingAfterSource = total - source
        let maxTranslation = remainingAfterSource - minDictionaryHeight
        let translation = clamp(safeTranslation * total, min: minTranslationHeight, max: maxTranslation)
        let dictionary = max(total - source - translation, 0)

        return Heights(source: source, translation: translation, dictionary: dictionary)
    }

    /// 基于拖拽起始比例与全局竖直位移，计算新的原文栏比例（无局部坐标系反馈抖动）。
    static func updatedSourceFraction(
        startFraction: Double,
        deltaY: CGFloat,
        usableHeight: CGFloat,
        hasDictionary: Bool
    ) -> Double {
        guard usableHeight > 0 else { return sanitizedFraction(startFraction, fallback: defaultSourceFraction) }
        let trailingMin = hasDictionary ? (minTranslationHeight + minDictionaryHeight) : minTranslationHeight
        let minFraction = Double(minSourceHeight / usableHeight)
        let maxFraction = Double(max(usableHeight - trailingMin, minSourceHeight) / usableHeight)
        let raw = startFraction + Double(deltaY / usableHeight)
        return Double(clamp(CGFloat(raw), min: CGFloat(minFraction), max: CGFloat(maxFraction)))
    }

    /// 左右布局的宽度分配结果（译文在左、原文在右）。
    struct Widths: Sendable, Equatable {
        let translation: CGFloat
        let source: CGFloat
    }

    /// 计算左右布局两栏实际宽度，保证和等于 `usableWidth`，极窄时按最小宽度等比收敛。
    static func resolveWidths(
        usableWidth: CGFloat,
        translationFraction: Double
    ) -> Widths {
        let total = max(usableWidth, 0)
        guard total > 0 else { return Widths(translation: 0, source: 0) }

        let safe = CGFloat(sanitizedFraction(translationFraction, fallback: defaultHorizontalTranslationFraction))
        let minSum = minTranslationWidth + minSourceWidth
        if total <= minSum {
            let scale = total / minSum
            let translation = minTranslationWidth * scale
            return Widths(translation: translation, source: total - translation)
        }
        let maxTranslation = total - minSourceWidth
        let translation = clamp(safe * total, min: minTranslationWidth, max: maxTranslation)
        return Widths(translation: translation, source: total - translation)
    }

    /// 基于拖拽起始比例与全局水平位移，计算新的译文栏宽度比例（左右布局）。
    static func updatedHorizontalTranslationFraction(
        startFraction: Double,
        deltaX: CGFloat,
        usableWidth: CGFloat
    ) -> Double {
        guard usableWidth > 0 else {
            return sanitizedFraction(startFraction, fallback: defaultHorizontalTranslationFraction)
        }
        let minFraction = Double(minTranslationWidth / usableWidth)
        let maxFraction = Double(max(usableWidth - minSourceWidth, minTranslationWidth) / usableWidth)
        let raw = startFraction + Double(deltaX / usableWidth)
        return Double(clamp(CGFloat(raw), min: CGFloat(minFraction), max: CGFloat(maxFraction)))
    }

    /// 基于拖拽起始比例与全局竖直位移，计算新的译文栏比例（仅 3 栏模式使用）。
    static func updatedTranslationFraction(
        startFraction: Double,
        deltaY: CGFloat,
        usableHeight: CGFloat,
        sourceHeight: CGFloat
    ) -> Double {
        guard usableHeight > 0 else {
            return sanitizedFraction(startFraction, fallback: defaultTranslationFraction)
        }
        let remaining = max(usableHeight - sourceHeight, minTranslationHeight)
        let maxTranslationHeight = max(remaining - minDictionaryHeight, minTranslationHeight)
        let minFraction = Double(minTranslationHeight / usableHeight)
        let maxFraction = Double(maxTranslationHeight / usableHeight)
        let raw = startFraction + Double(deltaY / usableHeight)
        return Double(clamp(CGFloat(raw), min: CGFloat(minFraction), max: CGFloat(maxFraction)))
    }

    private static func clamp(_ value: CGFloat, min minValue: CGFloat, max maxValue: CGFloat) -> CGFloat {
        let upper = max(maxValue, minValue)
        return Swift.min(Swift.max(value, minValue), upper)
    }
}

/// 词典音标展示辅助（方向循环逻辑在 TranslationViewModel.cycleTargetOverride）。
enum DirectionCycle {
    /// 规范化音标展示：服务端返回裸音标（如 "həˈlō"）时包裹斜线。
    static func formattedPhonetic(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if (trimmed.hasPrefix("/") && trimmed.hasSuffix("/")) ||
            (trimmed.hasPrefix("[") && trimmed.hasSuffix("]")) {
            return trimmed
        }
        return "/\(trimmed)/"
    }
}

/// 翻译面板的语义化表面色与边框令牌，自动适配浅色与深色模式下的 Liquid Glass 材质。
enum PanelSurface {
    static func inputFill(colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color.primary.opacity(0.055)
            : Color(nsColor: .textBackgroundColor).opacity(0.45)
    }

    static func outputFill(colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color.primary.opacity(0.075)
            : Color(nsColor: .textBackgroundColor).opacity(0.62)
    }

    static func controlFill(colorScheme: ColorScheme, hovered: Bool) -> Color {
        if hovered {
            return Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.10)
        }
        return Color.primary.opacity(colorScheme == .dark ? 0.075 : 0.055)
    }

    static func border(colorScheme: ColorScheme, focused: Bool = false) -> Color {
        if focused {
            return Color.accentColor.opacity(colorScheme == .dark ? 0.65 : 0.55)
        }
        return Color(nsColor: .separatorColor).opacity(colorScheme == .dark ? 0.55 : 0.45)
    }

    static func hairline(active: Bool) -> Color {
        Color(nsColor: .separatorColor).opacity(active ? 0.85 : 0.35)
    }

    static func grabber(dragging: Bool, hovering: Bool) -> Color {
        if dragging {
            return Color.primary.opacity(0.45)
        }
        if hovering {
            return Color.primary.opacity(0.30)
        }
        return Color.primary.opacity(0.16)
    }
}

import AppKit
import Foundation
import Testing
@testable import QuickTranslate

/// UI 精修单元测试：分栏几何、比例钳制、方向循环、音标格式化与面板快捷键行为。
struct UIPolishTests {
    // MARK: - PaneLayout

    @Test("2 栏高度分配：总和精确等于可用高度且满足最小高度")
    func twoPaneHeightsSumExactly() {
        let heights = PaneLayout.resolveHeights(
            usableHeight: 400,
            hasDictionary: false,
            sourceFraction: 0.38,
            translationFraction: 0.36
        )
        #expect(abs((heights.source + heights.translation) - 400) < 0.001)
        #expect(heights.dictionary == 0)
        #expect(heights.source >= PaneLayout.minSourceHeight)
        #expect(heights.translation >= PaneLayout.minTranslationHeight)
    }

    @Test("3 栏高度分配（含词典）：总和精确等于可用高度且均满足最小高度")
    func threePaneHeightsSumExactly() {
        let heights = PaneLayout.resolveHeights(
            usableHeight: 360,
            hasDictionary: true,
            sourceFraction: 0.38,
            translationFraction: 0.36
        )
        #expect(abs((heights.source + heights.translation + heights.dictionary) - 360) < 0.001)
        #expect(heights.source >= PaneLayout.minSourceHeight)
        #expect(heights.translation >= PaneLayout.minTranslationHeight)
        #expect(heights.dictionary >= PaneLayout.minDictionaryHeight)
    }

    @Test("极矮窗口下 3 栏等比收敛不溢出")
    func compactWindowScalesProportionallyWithoutOverflow() {
        let heights = PaneLayout.resolveHeights(
            usableHeight: 150,
            hasDictionary: true,
            sourceFraction: 0.5,
            translationFraction: 0.5
        )
        #expect(abs((heights.source + heights.translation + heights.dictionary) - 150) < 0.001)
        #expect(heights.source > 0)
        #expect(heights.translation > 0)
        #expect(heights.dictionary > 0)
    }

    @Test("异常持久化比例自动回退默认值")
    func invalidFractionsFallbackToDefault() {
        #expect(PaneLayout.sanitizedFraction(.nan, fallback: 0.38) == 0.38)
        #expect(PaneLayout.sanitizedFraction(.infinity, fallback: 0.38) == 0.38)
        #expect(PaneLayout.sanitizedFraction(-0.2, fallback: 0.38) == 0.38)
        #expect(PaneLayout.sanitizedFraction(1.2, fallback: 0.38) == 0.38)
        #expect(PaneLayout.sanitizedFraction(0.45, fallback: 0.38) == 0.45)
    }

    @Test("拖拽更新分栏比例时严格钳制在最小/最大边界内")
    func dragFractionClampsWithinBounds() {
        let topClamped = PaneLayout.updatedSourceFraction(
            startFraction: 0.4,
            deltaY: -500,
            usableHeight: 400,
            hasDictionary: false
        )
        #expect(abs(topClamped - Double(PaneLayout.minSourceHeight / 400)) < 0.001)

        let bottomClamped = PaneLayout.updatedSourceFraction(
            startFraction: 0.4,
            deltaY: 500,
            usableHeight: 400,
            hasDictionary: true
        )
        let maxSource = (400 - PaneLayout.minTranslationHeight - PaneLayout.minDictionaryHeight) / 400
        #expect(abs(bottomClamped - Double(maxSource)) < 0.001)

        let transClamped = PaneLayout.updatedTranslationFraction(
            startFraction: 0.35,
            deltaY: 500,
            usableHeight: 400,
            sourceHeight: 120
        )
        let maxTrans = (400 - 120 - PaneLayout.minDictionaryHeight) / 400
        #expect(abs(transClamped - Double(maxTrans)) < 0.001)
    }

    // MARK: - DirectionCycle & Phonetic

    @Test("⌘L 翻译方向循环顺序：自动 → en → zh-CN → 自动")
    func directionCycleOrder() {
        #expect(DirectionCycle.nextOverride(after: nil) == "en")
        #expect(DirectionCycle.nextOverride(after: "en") == "zh-CN")
        #expect(DirectionCycle.nextOverride(after: "zh-CN") == nil)
        #expect(DirectionCycle.nextOverride(after: "ja") == nil)
    }

    @Test("音标格式化：裸音标包裹斜线，已有分隔符不重复包裹")
    func phoneticFormatting() {
        #expect(DirectionCycle.formattedPhonetic("həˈlō") == "/həˈlō/")
        #expect(DirectionCycle.formattedPhonetic("/rən/") == "/rən/")
        #expect(DirectionCycle.formattedPhonetic("[kənˈkərənsē]") == "[kənˈkərənsē]")
        #expect(DirectionCycle.formattedPhonetic("   ") == "")
    }

    // MARK: - TranslationPanel

    @Test("TranslationPanel 窗口属性与 Esc / ⌘W 关闭行为")
    @MainActor
    func translationPanelKeyEquivalentsAndProperties() throws {
        let panel = TranslationPanel(contentRect: NSRect(x: 0, y: 0, width: 640, height: 480))
        #expect(panel.canBecomeKey == true)
        #expect(panel.canBecomeMain == false)
        #expect(panel.isReleasedWhenClosed == false)

        panel.orderFront(nil)
        #expect(panel.isVisible == true)

        let escEvent = try #require(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: panel.windowNumber,
            context: nil,
            characters: "\u{1B}",
            charactersIgnoringModifiers: "\u{1B}",
            isARepeat: false,
            keyCode: 53
        ))
        #expect(panel.performKeyEquivalent(with: escEvent) == true)
        #expect(panel.isVisible == false)

        panel.orderFront(nil)
        #expect(panel.isVisible == true)

        let cmdWEvent = try #require(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [.command],
            timestamp: 0,
            windowNumber: panel.windowNumber,
            context: nil,
            characters: "w",
            charactersIgnoringModifiers: "w",
            isARepeat: false,
            keyCode: 13
        ))
        #expect(panel.performKeyEquivalent(with: cmdWEvent) == true)
        #expect(panel.isVisible == false)
    }
}

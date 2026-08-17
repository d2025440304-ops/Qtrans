import AppKit

/// 翻译窗口：可复用的浮动面板（ADR-006）。
///
/// - 无边框、半透明毛玻璃（Spotlight 风格）
/// - `nonactivatingPanel`：显示时不抢走用户前台应用，但面板自身可成为 key
///   （输入框可直接获得焦点）
/// - Esc 关闭由 `cancelOperation` 处理
final class TranslationPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        hidesOnDeactivate = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        animationBehavior = .utilityWindow
    }

    /// 无边框窗口默认不可成为 key，必须重写以支持文本输入。
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    /// Esc 关闭（PRODUCT.md §6 键盘优先）。
    override func cancelOperation(_ sender: Any?) {
        orderOut(nil)
    }
}

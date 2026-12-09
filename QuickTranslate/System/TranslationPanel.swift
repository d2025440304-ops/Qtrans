import AppKit

/// 翻译窗口：可复用的浮动面板（ADR-006）。
///
/// - 无边框、透明背景，内容由 SwiftUI Liquid Glass 渲染
/// - 顶栏拖拽区移动窗口；四角缩放手柄由内容层提供
/// - `nonactivatingPanel`：显示时不抢走用户前台应用，但面板自身可成为 key
///   （输入框可直接获得焦点）
/// - Esc（输入法未组字时）与 ⌘W 均可立即关闭面板
final class TranslationPanel: NSPanel {
    private static let escapeKeyCode: UInt16 = 53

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
        // WindowServer 会把 1px 黑色描边画进窗口阴影：完全透明的无边框窗口
        // 四周因此出现一圈黑边，四角与玻璃高光叠成接缝。关闭系统阴影即可
        // 同时去掉描边；面板的层次由玻璃材质自身的边缘高光承担。
        hasShadow = false
        // 面板单例复用，关闭时仅隐藏而不释放底层窗口资源。
        isReleasedWhenClosed = false
        // 不使用 isMovableByWindowBackground（会让所有空白区域都可拖，误触）。
        // 移动窗口由内容层顶部的 DragBar 接管，调用 NSWindow.performDrag。
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        animationBehavior = .utilityWindow
    }

    /// 无边框窗口默认不可成为 key，必须重写以支持文本输入；
    /// 浮动工具面板不抢占主窗口身份，避免与设置窗口冲突。
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Esc 关闭（PRODUCT.md §6 键盘优先）。
    override func cancelOperation(_ sender: Any?) {
        orderOut(nil)
    }

    /// 面板级快捷键：Esc（输入法组字中让位于候选词取消）与 ⌘W 关闭面板。
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        if modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "w" {
            cancelOperation(nil)
            return true
        }

        if event.keyCode == Self.escapeKeyCode, modifiers.isEmpty {
            if let textView = firstResponder as? NSTextView, textView.hasMarkedText() {
                return super.performKeyEquivalent(with: event)
            }
            cancelOperation(nil)
            return true
        }

        return super.performKeyEquivalent(with: event)
    }

    /// 面板复用：SwiftUI `onAppear` 只在首次触发，隐藏后再唤起时
    /// 需要此通知让内容层重新聚焦输入框（PRODUCT.md §2）。
    override func becomeKey() {
        super.becomeKey()
        NotificationCenter.default.post(name: .translationPanelDidBecomeKey, object: nil)
    }
}

extension Notification.Name {
    /// 翻译面板即将显示：内容层应重置输入与结果（每次唤起即空白可输入）。
    static let translationPanelWillReset = Notification.Name("TranslationPanelWillReset")
    /// 翻译面板成为 key 窗口时发出（用于重新聚焦输入框）。
    static let translationPanelDidBecomeKey = Notification.Name("TranslationPanelDidBecomeKey")
    /// 读取到前台应用选中文字（object 为文本），面板内容层据此自动填充翻译。
    static let selectionDidRead = Notification.Name("SelectionDidRead")
    /// 面板布局切到左右时发出：窗口过窄时由 WindowManager 自动加宽。
    static let panelLayoutDidChange = Notification.Name("PanelLayoutDidChange")
}

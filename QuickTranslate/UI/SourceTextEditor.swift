import AppKit
import SwiftUI

/// 原文编辑器：基于 AppKit NSTextView，保留原生编辑、撤销与 IME 体验。
/// 自动软换行 + 纵向滚动；关闭智能引号/破折号以保护代码与技术术语；
/// ↩ / ⌘↩ 立即翻译，⇧↩ / ⌥↩ 换行，Tab 切换焦点，⌘C 无选区时复制译文。
struct SourceTextEditor: NSViewRepresentable {
    @Binding var text: String
    let fontSize: CGFloat
    let focusRequestID: Int
    let onFocusChange: (Bool) -> Void
    let onSubmit: () -> Void
    let onCopyResult: () -> Bool
    let onCycleDirection: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            text: $text,
            onFocusChange: onFocusChange
        )
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = 4

        let textView = SourceTextView()
        textView.delegate = context.coordinator
        textView.onSubmit = onSubmit
        textView.onCopyResult = onCopyResult
        textView.onCycleDirection = onCycleDirection
        textView.onFocusChange = { [weak coordinator = context.coordinator] focused in
            coordinator?.handleFocusChange(focused)
        }

        textView.font = .systemFont(ofSize: fontSize, weight: .regular)
        textView.textColor = .labelColor
        textView.insertionPointColor = .controlAccentColor
        textView.defaultParagraphStyle = paragraphStyle
        textView.typingAttributes = [
            .font: NSFont.systemFont(ofSize: fontSize, weight: .regular),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraphStyle,
        ]
        textView.backgroundColor = .clear
        textView.drawsBackground = false
        textView.isRichText = false
        textView.importsGraphics = false
        textView.isEditable = true
        textView.isSelectable = true
        textView.allowsUndo = true
        // 面向技术文本场景关闭智能替换，避免破坏引号、参数短横线与代码片段。
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false

        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainerInset = NSSize(width: 12, height: 10)
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.containerSize = NSSize(
            width: scrollView.contentSize.width,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.textContainer?.widthTracksTextView = true
        textView.setAccessibilityLabel("原文输入框")
        textView.string = text

        scrollView.documentView = textView
        context.coordinator.textView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? SourceTextView else { return }
        context.coordinator.onFocusChange = onFocusChange
        textView.onSubmit = onSubmit
        textView.onCopyResult = onCopyResult
        textView.onCycleDirection = onCycleDirection

        if textView.font?.pointSize != fontSize {
            textView.font = .systemFont(ofSize: fontSize, weight: .regular)
            var attributes = textView.typingAttributes
            attributes[.font] = NSFont.systemFont(ofSize: fontSize, weight: .regular)
            textView.typingAttributes = attributes
        }

        if textView.string != text {
            textView.string = text
        }

        // 仅在显式请求聚焦（窗口首次出现或重新 becomeKey）时设置 firstResponder，
        // 避免无关 SwiftUI 重绘打断用户在译文区的文字选择或 Tab 导航。
        if context.coordinator.lastHandledFocusRequestID != focusRequestID {
            if let window = textView.window {
                context.coordinator.lastHandledFocusRequestID = focusRequestID
                if window.firstResponder !== textView {
                    window.makeFirstResponder(textView)
                }
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        weak var textView: SourceTextView?
        var onFocusChange: (Bool) -> Void
        var lastHandledFocusRequestID = -1
        private let text: Binding<String>

        init(text: Binding<String>, onFocusChange: @escaping (Bool) -> Void) {
            self.text = text
            self.onFocusChange = onFocusChange
        }

        func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            if text.wrappedValue != textView.string {
                text.wrappedValue = textView.string
            }
        }

        func handleFocusChange(_ focused: Bool) {
            DispatchQueue.main.async { [weak self] in
                self?.onFocusChange(focused)
            }
        }
    }
}

final class SourceTextView: NSTextView {
    private static let returnKeyCode: UInt16 = 36
    private static let numpadEnterKeyCode: UInt16 = 76

    var onSubmit: () -> Void = {}
    var onCopyResult: () -> Bool = { false }
    var onCycleDirection: () -> Void = {}
    var onFocusChange: (Bool) -> Void = { _ in }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted {
            onFocusChange(true)
        }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned {
            onFocusChange(false)
        }
        return resigned
    }

    override func cancelOperation(_ sender: Any?) {
        if hasMarkedText() {
            super.cancelOperation(sender)
        } else {
            window?.cancelOperation(sender)
        }
    }

    override func doCommand(by selector: Selector) {
        if selector == #selector(NSResponder.insertNewline(_:)) {
            if hasMarkedText() {
                super.doCommand(by: selector)
                return
            }
            let modifiers = NSApp.currentEvent?.modifierFlags.intersection(.deviceIndependentFlagsMask) ?? []
            if modifiers.contains(.shift) || modifiers.contains(.option) {
                super.doCommand(by: selector)
            } else {
                onSubmit()
            }
            return
        }
        if selector == #selector(NSResponder.insertTab(_:)) {
            window?.selectNextKeyView(self)
            return
        }
        if selector == #selector(NSResponder.insertBacktab(_:)) {
            window?.selectPreviousKeyView(self)
            return
        }
        super.doCommand(by: selector)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // 仅在自身为当前焦点时接管快捷键，避免抢占译文/词典区的选区复制。
        guard window?.firstResponder === self else {
            return super.performKeyEquivalent(with: event)
        }

        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let key = event.charactersIgnoringModifiers?.lowercased()

        if modifiers == .command,
           event.keyCode == Self.returnKeyCode || event.keyCode == Self.numpadEnterKeyCode {
            onSubmit()
            return true
        }

        if modifiers == .command, key == "l" {
            onCycleDirection()
            return true
        }

        if modifiers == [.command, .shift], key == "c" {
            return onCopyResult()
        }

        if modifiers == .command, key == "c" {
            if selectedRange().length > 0 {
                copy(nil)
                return true
            }
            return onCopyResult()
        }

        // 非激活 NSPanel 场景下前台菜单栏可能属于其他应用，显式保障标准编辑快捷键可用。
        if modifiers == .command {
            switch key {
            case "a":
                selectAll(nil)
                return true
            case "v":
                paste(nil)
                return true
            case "x":
                cut(nil)
                return true
            case "z":
                undoManager?.undo()
                return true
            default:
                break
            }
        } else if modifiers == [.command, .shift], key == "z" {
            undoManager?.redo()
            return true
        }

        return super.performKeyEquivalent(with: event)
    }
}

import AppKit
import SwiftUI

/// 翻译窗口内容（macOS 26 Liquid Glass 原生面板）。
///
/// 出现即聚焦输入框；输入带 debounce 自动翻译并自动选择中英方向；
/// 全键盘可达：↩/⌘↩ 立即翻译、⇧↩ 换行、⌘C 复制译文、⌘L 切换方向、Esc/⌘W 关闭。
struct TranslationView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.controlActiveState) private var controlActiveState

    @StateObject private var viewModel = TranslationViewModel()
    /// 一次性聚焦触发计数器：仅在窗口出现或重新成为 key 时递增，避免普通重绘抢焦点。
    @State private var focusRequestID = 0
    @State private var isEditorFocused = false
    @State private var isDirectionHovered = false
    @State private var isCloseHovered = false
    @State private var isClearHovered = false
    @State private var isCopyHovered = false
    @State private var isRetryHovered = false
    @State private var copied = false
    @State private var copyResetTask: Task<Void, Never>?

    /// 分栏比例持久化（UserDefaults），窗口缩放与重启后均保持用户的阅读偏好。
    @AppStorage(PaneLayout.sourceFractionKey)
    private var sourcePaneFraction: Double = PaneLayout.defaultSourceFraction
    @AppStorage(PaneLayout.translationFractionKey)
    private var translationPaneFraction: Double = PaneLayout.defaultTranslationFraction

    /// 粘贴检测：面板显示时记录的剪贴板 changeCount 基线。
    /// 输入文本突变且剪贴板变化 -> 视为粘贴，跳过 debounce 立即翻译。
    @State private var pasteboardBaseline: Int = 0

    private let onClose: () -> Void

    /// 四角缩放手柄命中区尺寸：严格落于外边距内，不遮挡顶栏按钮。
    private static let resizeHandleSize: CGFloat = 16
    private static let outerCornerRadius: CGFloat = 24
    private static let innerCornerRadius: CGFloat = 12

    init(onClose: @escaping () -> Void = {}) {
        self.onClose = onClose
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerBar

            splitContent
                .padding(.horizontal, 18)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            keyboardHintBar
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 12)
        }
        .frame(minWidth: 440, minHeight: 360, alignment: .topLeading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Self.outerCornerRadius))
        .overlay(alignment: .topLeading) {
            CornerResizeHandle(corner: .topLeft)
                .frame(width: Self.resizeHandleSize, height: Self.resizeHandleSize)
        }
        .overlay(alignment: .topTrailing) {
            CornerResizeHandle(corner: .topRight)
                .frame(width: Self.resizeHandleSize, height: Self.resizeHandleSize)
        }
        .overlay(alignment: .bottomLeading) {
            CornerResizeHandle(corner: .bottomLeft)
                .frame(width: Self.resizeHandleSize, height: Self.resizeHandleSize)
        }
        .overlay(alignment: .bottomTrailing) {
            CornerResizeHandle(corner: .bottomRight)
                .frame(width: Self.resizeHandleSize, height: Self.resizeHandleSize)
        }
        // 非输入框聚焦时的面板快捷键兜底（输入框聚焦时由 SourceTextView 精确处理选区与 IME）。
        .onKeyPress(keys: [.init("c")]) { press in
            guard press.phase == .down, press.modifiers.contains(.command) else {
                return .ignored
            }
            if press.modifiers.contains(.shift) {
                return triggerCopyResult() ? .handled : .ignored
            }
            guard !viewModel.resultText.isEmpty,
                  NSPasteboard.general.string(forType: .string) != viewModel.resultText else {
                return .ignored
            }
            return triggerCopyResult() ? .handled : .ignored
        }
        .onKeyPress(keys: [.init("l")]) { press in
            guard press.phase == .down, press.modifiers == .command else {
                return .ignored
            }
            cycleDirection()
            return .handled
        }
        .onKeyPress(keys: [.return]) { press in
            guard press.phase == .down, !isEditorFocused,
                  press.modifiers.isEmpty || press.modifiers == .command else {
                return .ignored
            }
            guard !viewModel.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return .ignored
            }
            viewModel.translateImmediately(viewModel.inputText)
            return .handled
        }
        .onAppear {
            focusRequestID += 1
            pasteboardBaseline = NSPasteboard.general.changeCount
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: .translationPanelWillReset)) { _ in
            // 每次唤起重置：清空上轮输入/译文/错误与复制态，并恢复设置中的默认方向。
            copyResetTask?.cancel()
            copyResetTask = nil
            copied = false
            viewModel.reset()
            viewModel.applyDefaultDirection(AppSettings().defaultDirection)
            pasteboardBaseline = NSPasteboard.general.changeCount
        }
        // 选中文字自动读取：读取到文本时填充并立即翻译（跳过 debounce）。
        // 只接受唤起前捕获、且用户尚未输入的结果，避免覆盖正在输入的内容。
        .onReceive(NotificationCenter.default.publisher(for: .selectionDidRead)) { note in
            guard let payload = note.object as? SelectionPayload else { return }
            viewModel.fillSelection(payload.text, capturedAt: payload.capturedAt)
        }
        // 粘贴跳过 debounce：剪贴板新内容 + 输入文本较基线突变（>20 字符）
        // 视为粘贴，立即翻译而非再等 250ms（P2 性能优化）。
        .onChange(of: viewModel.inputText) { oldText, newText in
            guard pasteboardBaseline > 0,
                  NSPasteboard.general.changeCount != pasteboardBaseline,
                  abs(newText.count - oldText.count) > 20 else { return }
            pasteboardBaseline = NSPasteboard.general.changeCount
            viewModel.translateImmediately(newText)
        }
        // 窗口复用时 onAppear 不再触发；面板每次成为 key 时重新聚焦输入框。
        .onReceive(NotificationCenter.default.publisher(for: .translationPanelDidBecomeKey)) { _ in
            focusRequestID += 1
            pasteboardBaseline = NSPasteboard.general.changeCount
        }
    }

    // MARK: - Header

    /// 顶栏：背景铺设原生 DragBar，空白区均可拖动窗口，且绝不遮挡按钮交互。
    private var headerBar: some View {
        HStack(spacing: 10) {
            directionBadge
            Spacer(minLength: 16)
            closeButton
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .background(DragBar())
    }

    private var directionBadge: some View {
        Menu {
            directionMenuItem(title: "自动检测（中英互译）", override: nil)
            Divider()
            directionMenuItem(title: "中文 → English", override: "en")
            directionMenuItem(title: "English → 中文", override: "zh-CN")
        } label: {
            HStack(spacing: 5) {
                Text(viewModel.directionText)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.85))
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                PanelSurface.controlFill(colorScheme: colorScheme, hovered: isDirectionHovered),
                in: Capsule()
            )
            .overlay(
                Capsule().stroke(PanelSurface.border(colorScheme: colorScheme), lineWidth: 0.5)
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { isDirectionHovered = $0 }
        .help("切换翻译方向（⌘L）")
        .accessibilityLabel("翻译方向：\(viewModel.directionText)")
    }

    private func directionMenuItem(title: String, override: String?) -> some View {
        Button {
            viewModel.targetLanguageOverride = override
        } label: {
            if viewModel.targetLanguageOverride == override {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }

    private var closeButton: some View {
        Button(action: onClose) {
            Image(systemName: "xmark")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(isCloseHovered ? .primary : .secondary)
                .frame(width: 24, height: 24)
                .background(
                    PanelSurface.controlFill(colorScheme: colorScheme, hovered: isCloseHovered),
                    in: Circle()
                )
                .overlay(
                    Circle().stroke(PanelSurface.border(colorScheme: colorScheme), lineWidth: 0.5)
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isCloseHovered = $0 }
        .help("关闭（Esc）")
        .accessibilityLabel("关闭翻译窗口")
    }

    // MARK: - Resizable Split Content

    /// 内容区纵向分栏：原文、译文、词典各自独立滚动，分隔条支持全局坐标平滑拖拽并记忆比例。
    private var splitContent: some View {
        GeometryReader { proxy in
            let hasDictionary = viewModel.dictionary.map { !$0.isEmpty } ?? false
            let dividerCount = hasDictionary ? 2 : 1
            let usableHeight = max(
                proxy.size.height - PaneLayout.dividerHeight * CGFloat(dividerCount),
                0
            )
            let heights = PaneLayout.resolveHeights(
                usableHeight: usableHeight,
                hasDictionary: hasDictionary,
                sourceFraction: sourcePaneFraction,
                translationFraction: translationPaneFraction
            )

            VStack(spacing: 0) {
                sourcePane
                    .frame(height: heights.source)

                PaneDivider(
                    currentFraction: sourcePaneFraction,
                    onFractionDrag: { startFraction, deltaY in
                        sourcePaneFraction = PaneLayout.updatedSourceFraction(
                            startFraction: startFraction,
                            deltaY: deltaY,
                            usableHeight: usableHeight,
                            hasDictionary: hasDictionary
                        )
                    },
                    onReset: {
                        sourcePaneFraction = PaneLayout.defaultSourceFraction
                    }
                )

                translationPane
                    .frame(height: heights.translation)

                if hasDictionary, let dictionary = viewModel.dictionary {
                    PaneDivider(
                        currentFraction: translationPaneFraction,
                        onFractionDrag: { startFraction, deltaY in
                            translationPaneFraction = PaneLayout.updatedTranslationFraction(
                                startFraction: startFraction,
                                deltaY: deltaY,
                                usableHeight: usableHeight,
                                sourceHeight: heights.source
                            )
                        },
                        onReset: {
                            translationPaneFraction = PaneLayout.defaultTranslationFraction
                        }
                    )

                    dictionaryPane(dictionary)
                        .frame(height: heights.dictionary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    // MARK: - Source Pane

    private var sourcePane: some View {
        let isFocusedAndKey = isEditorFocused && controlActiveState == .key

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                paneTitle("原文")
                Spacer(minLength: 8)
                if !viewModel.inputText.isEmpty {
                    clearInputButton
                }
            }
            .frame(height: 20)

            ZStack(alignment: .topLeading) {
                SourceTextEditor(
                    text: $viewModel.inputText,
                    focusRequestID: focusRequestID,
                    onFocusChange: { focused in
                        isEditorFocused = focused
                    },
                    onSubmit: {
                        viewModel.translateImmediately(viewModel.inputText)
                    },
                    onCopyResult: {
                        triggerCopyResult()
                    },
                    onCycleDirection: {
                        cycleDirection()
                    }
                )
                .clipShape(RoundedRectangle(cornerRadius: Self.innerCornerRadius))

                if viewModel.inputText.isEmpty {
                    Text("输入或粘贴要翻译的文本…")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                PanelSurface.inputFill(colorScheme: colorScheme),
                in: RoundedRectangle(cornerRadius: Self.innerCornerRadius)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Self.innerCornerRadius)
                    .stroke(
                        PanelSurface.border(colorScheme: colorScheme, focused: isFocusedAndKey),
                        lineWidth: isFocusedAndKey ? 1 : 0.5
                    )
            )
        }
    }

    private var clearInputButton: some View {
        Button {
            viewModel.reset()
            focusRequestID += 1
        } label: {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(isClearHovered ? .secondary : .tertiary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isClearHovered = $0 }
        .help("清空原文")
        .accessibilityLabel("清空原文")
    }

    // MARK: - Translation Pane

    private var translationPane: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                paneTitle("译文")
                if viewModel.isLoading && !viewModel.resultText.isEmpty {
                    HStack(spacing: 4) {
                        ProgressView()
                            .controlSize(.mini)
                        Text("更新中…")
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(.tertiary)
                    }
                }
                Spacer(minLength: 8)
                if !viewModel.resultText.isEmpty {
                    copyButton
                }
            }
            .frame(height: 20)

            resultSurface
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(
                    PanelSurface.outputFill(colorScheme: colorScheme),
                    in: RoundedRectangle(cornerRadius: Self.innerCornerRadius)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Self.innerCornerRadius)
                        .stroke(PanelSurface.border(colorScheme: colorScheme), lineWidth: 0.5)
                )
        }
    }

    @ViewBuilder
    private var resultSurface: some View {
        if viewModel.isLoading && viewModel.resultText.isEmpty {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("正在翻译…")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else if let error = viewModel.errorMessage, !viewModel.isLoading {
            errorStateView(error)
        } else if viewModel.resultText.isEmpty {
            Text("翻译结果将显示在这里")
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            ScrollView {
                Text(viewModel.resultText)
                    .font(.system(size: 16, weight: .regular))
                    .lineSpacing(5)
                    .foregroundStyle(.primary)
                    .opacity(viewModel.isLoading ? 0.45 : 1.0)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
            }
            .scrollIndicators(.automatic)
        }
    }

    private func errorStateView(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.red)
                Text(message)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.primary)
            }

            HStack(spacing: 10) {
                Button {
                    viewModel.translateImmediately(viewModel.inputText)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                        Text("重试")
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        PanelSurface.controlFill(colorScheme: colorScheme, hovered: isRetryHovered),
                        in: Capsule()
                    )
                    .overlay(
                        Capsule().stroke(PanelSurface.border(colorScheme: colorScheme), lineWidth: 0.5)
                    )
                }
                .buttonStyle(.plain)
                .onHover { isRetryHovered = $0 }
                .help("重新翻译（↩）")

                Text("或按 ↩ 重新翻译")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var copyButton: some View {
        Button {
            _ = triggerCopyResult()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(copied ? "已复制" : "复制")
                    .font(.system(size: 11.5, weight: .medium))
            }
            .foregroundStyle(copied ? Color.green : (isCopyHovered ? Color.primary : Color.secondary))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                PanelSurface.controlFill(colorScheme: colorScheme, hovered: isCopyHovered),
                in: Capsule()
            )
            .overlay(
                Capsule().stroke(PanelSurface.border(colorScheme: colorScheme), lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
        .onHover { isCopyHovered = $0 }
        .help("复制译文（⌘C）")
        .accessibilityLabel(copied ? "已复制译文" : "复制译文")
    }

    // MARK: - Dictionary Pane

    private func dictionaryPane(_ dictionary: DictionaryEntry) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            paneTitle("词典")
                .frame(height: 20, alignment: .leading)

            ScrollView {
                WordCard(entry: dictionary, onSpeak: { viewModel.speakResult() })
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
            }
            .scrollIndicators(.automatic)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                PanelSurface.outputFill(colorScheme: colorScheme),
                in: RoundedRectangle(cornerRadius: Self.innerCornerRadius)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Self.innerCornerRadius)
                    .stroke(PanelSurface.border(colorScheme: colorScheme), lineWidth: 0.5)
            )
        }
    }

    // MARK: - Footer & Helpers

    private var keyboardHintBar: some View {
        HStack(spacing: 12) {
            keyHint("↩", "翻译")
            keyHint("⇧↩", "换行")
            keyHint("⌘C", "复制")
            keyHint("⌘L", "方向")
            Spacer(minLength: 4)
            keyHint("Esc", "关闭")
        }
        .font(.system(size: 10.5, weight: .regular))
        .foregroundStyle(.tertiary)
        .lineLimit(1)
        .frame(height: 16)
    }

    private func keyHint(_ shortcut: String, _ label: String) -> some View {
        HStack(spacing: 3) {
            Text(shortcut)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary.opacity(0.8))
            Text(label)
        }
    }

    private func paneTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.secondary)
    }

    @discardableResult
    private func triggerCopyResult() -> Bool {
        guard !viewModel.resultText.isEmpty else { return false }
        viewModel.copyResult()
        copied = true
        copyResetTask?.cancel()
        copyResetTask = Task {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled {
                copied = false
            }
        }
        return true
    }

    private func cycleDirection() {
        viewModel.targetLanguageOverride = DirectionCycle.nextOverride(
            after: viewModel.targetLanguageOverride
        )
    }
}

// MARK: - SourceTextEditor

/// 原文编辑器：基于 AppKit NSTextView，保留原生编辑、撤销与 IME 体验。
/// 自动软换行 + 纵向滚动；关闭智能引号/破折号以保护代码与技术术语；
/// ↩ / ⌘↩ 立即翻译，⇧↩ / ⌥↩ 换行，Tab 切换焦点，⌘C 无选区时复制译文。
private struct SourceTextEditor: NSViewRepresentable {
    @Binding var text: String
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

        textView.font = .systemFont(ofSize: 15, weight: .regular)
        textView.textColor = .labelColor
        textView.insertionPointColor = .controlAccentColor
        textView.defaultParagraphStyle = paragraphStyle
        textView.typingAttributes = [
            .font: NSFont.systemFont(ofSize: 15, weight: .regular),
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

private final class SourceTextView: NSTextView {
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

// MARK: - PaneDivider

/// 内容分栏之间的可拖拽分隔条。
///
/// 采用全局坐标系 + 拖拽起点比例锚定，消除局部坐标系移动引起的反馈抖动；
/// 严格配对 `NSCursor.push/pop`（含 onDisappear 清理），双击恢复默认比例。
private struct PaneDivider: View {
    let currentFraction: Double
    let onFractionDrag: (_ startFraction: Double, _ deltaY: CGFloat) -> Void
    let onReset: () -> Void

    @State private var isHovering = false
    @State private var isDragging = false
    @State private var dragStartFraction: Double?
    @State private var cursorPushed = false

    var body: some View {
        let isActive = isHovering || isDragging

        ZStack {
            Rectangle()
                .fill(PanelSurface.hairline(active: isActive))
                .frame(height: 0.5)

            Capsule()
                .fill(PanelSurface.grabber(dragging: isDragging, hovering: isHovering))
                .frame(width: isActive ? 40 : 32, height: isActive ? 3.5 : 3)
        }
        .frame(
            maxWidth: .infinity,
            minHeight: PaneLayout.dividerHeight,
            maxHeight: PaneLayout.dividerHeight
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
            syncCursor()
        }
        .onTapGesture(count: 2) {
            onReset()
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    if dragStartFraction == nil {
                        dragStartFraction = currentFraction
                        isDragging = true
                        syncCursor()
                    }
                    if let start = dragStartFraction {
                        onFractionDrag(start, value.translation.height)
                    }
                }
                .onEnded { _ in
                    dragStartFraction = nil
                    isDragging = false
                    syncCursor()
                }
        )
        .onDisappear {
            if cursorPushed {
                NSCursor.pop()
                cursorPushed = false
            }
        }
        .accessibilityLabel("调整区域高度")
        .help("拖动调整区域高度，双击恢复默认")
    }

    private func syncCursor() {
        let shouldShowResize = isHovering || isDragging
        if shouldShowResize, !cursorPushed {
            NSCursor.resizeUpDown.push()
            cursorPushed = true
        } else if !shouldShowResize, cursorPushed {
            NSCursor.pop()
            cursorPushed = false
        }
    }
}

// MARK: - WordCard

/// 单词词典卡片（PRODUCT.md 场景 C）：顶部对齐音标与朗读，下方按词性左对齐分组释义。
private struct WordCard: View {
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

// MARK: - Window Drag & Corner Resize

/// 顶部拖拽条：原生 AppKit 窗口拖动，无任何视觉残留。
private struct DragBar: NSViewRepresentable {
    func makeNSView(context: Context) -> DragBarView { DragBarView() }
    func updateNSView(_ view: DragBarView, context: Context) {}
}

private final class DragBarView: NSView {
    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }
}

/// 四角缩放手柄：AppKit 原生事件循环，拖动时锚定对角，结束后刷新窗口阴影。
private struct CornerResizeHandle: NSViewRepresentable {
    enum Corner {
        case topLeft
        case topRight
        case bottomLeft
        case bottomRight
    }

    let corner: Corner

    func makeNSView(context: Context) -> CornerResizeView {
        CornerResizeView(corner: corner)
    }

    func updateNSView(_ view: CornerResizeView, context: Context) {}
}

private final class CornerResizeView: NSView {
    private let corner: CornerResizeHandle.Corner

    init(corner: CornerResizeHandle.Corner) {
        self.corner = corner
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: Self.cursor(for: corner))
    }

    /// 优先使用系统原生斜向 resize cursor（私有 API），失败回落到自适应 SF Symbol 光标。
    private static func cursor(for corner: CornerResizeHandle.Corner) -> NSCursor {
        let privateName: String
        let symbolName: String
        switch corner {
        case .topLeft, .bottomRight:
            privateName = "_windowResizeNorthWestSouthEastCursor"
            symbolName = "arrow.up.left.and.arrow.down.right"
        case .topRight, .bottomLeft:
            privateName = "_windowResizeNorthEastSouthWestCursor"
            symbolName = "arrow.up.right.and.arrow.down.left"
        }
        if let cls = NSCursor.self as AnyObject as? NSObject,
           let cursor = cls.value(forKey: privateName) as? NSCursor {
            return cursor
        }
        return makeSymbolCursor(symbolName: symbolName)
    }

    private static func makeSymbolCursor(symbolName: String) -> NSCursor {
        let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.labelColor]))
        guard let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(config), image.size.width > 0 else {
            return .crosshair
        }
        return NSCursor(
            image: image,
            hotSpot: NSPoint(x: image.size.width / 2, y: image.size.height / 2)
        )
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        let startFrame = window.frame
        let startPoint = NSEvent.mouseLocation

        while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            if next.type == .leftMouseUp {
                break
            }
            let current = NSEvent.mouseLocation
            let delta = CGPoint(
                x: current.x - startPoint.x,
                y: current.y - startPoint.y
            )
            window.setFrame(
                resizedFrame(from: startFrame, by: delta, window: window),
                display: true
            )
        }
        window.invalidateShadow()
    }

    private func resizedFrame(
        from startFrame: NSRect,
        by delta: CGPoint,
        window: NSWindow
    ) -> NSRect {
        func clamped(_ value: CGFloat, min minValue: CGFloat, max maxValue: CGFloat) -> CGFloat {
            min(max(value, minValue), maxValue)
        }

        var frame = startFrame
        switch corner {
        case .bottomRight:
            frame.size.width = clamped(
                startFrame.width + delta.x,
                min: window.minSize.width,
                max: window.maxSize.width
            )
            frame.size.height = clamped(
                startFrame.height - delta.y,
                min: window.minSize.height,
                max: window.maxSize.height
            )
            frame.origin.y = startFrame.maxY - frame.height
        case .bottomLeft:
            frame.size.width = clamped(
                startFrame.width - delta.x,
                min: window.minSize.width,
                max: window.maxSize.width
            )
            frame.size.height = clamped(
                startFrame.height - delta.y,
                min: window.minSize.height,
                max: window.maxSize.height
            )
            frame.origin.x = startFrame.maxX - frame.width
            frame.origin.y = startFrame.maxY - frame.height
        case .topRight:
            frame.size.width = clamped(
                startFrame.width + delta.x,
                min: window.minSize.width,
                max: window.maxSize.width
            )
            frame.size.height = clamped(
                startFrame.height + delta.y,
                min: window.minSize.height,
                max: window.maxSize.height
            )
        case .topLeft:
            frame.size.width = clamped(
                startFrame.width - delta.x,
                min: window.minSize.width,
                max: window.maxSize.width
            )
            frame.size.height = clamped(
                startFrame.height + delta.y,
                min: window.minSize.height,
                max: window.maxSize.height
            )
            frame.origin.x = startFrame.maxX - frame.width
        }
        return frame
    }
}

import AppKit
import SwiftUI

/// 翻译窗口内容（macOS 26 Liquid Glass 风格）。
///
/// 出现即聚焦输入框；输入带 debounce 自动翻译并自动选择中英方向；
/// 右上角 X 按钮与 Esc 均可关闭窗口（Esc 由面板处理）。
struct TranslationView: View {
    @StateObject private var viewModel = TranslationViewModel()
    @State private var inputFocused = false
    @State private var isCloseHovered = false
    @State private var copied = false
    @State private var copyResetTask: Task<Void, Never>?
    /// 内容区的分隔条状态，按比例保存，窗口整体缩放后仍保持相近的阅读布局。
    @State private var sourcePaneFraction: CGFloat = 0.38
    @State private var translationPaneFraction: CGFloat = 0.34
    /// 粘贴检测：面板显示时记录的剪贴板 changeCount 基线。
    /// 输入文本突变且剪贴板变化 -> 视为粘贴，跳过 debounce 立即翻译。
    @State private var pasteboardBaseline: Int = 0

    private let onClose: () -> Void

    /// 四角缩放手柄命中区尺寸。
    private static let resizeHandleSize: CGFloat = 28

    init(onClose: @escaping () -> Void = {}) {
        self.onClose = onClose
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                directionBadge
                Spacer(minLength: 12)
                closeButton
            }

            splitContent
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(22)
        .frame(minWidth: 440, minHeight: 360, alignment: .topLeading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 26))
        .overlay(alignment: .top) {
            DragBar()
                .frame(height: 24)
                .contentShape(Rectangle())
        }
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
        // ⌘C 复制译文（键盘优先，PRODUCT.md §6）；剪贴板内容与译文相同
        // 意味着刚刚复制过（或原句输入框有选区走系统默认），不劫持输入框复制。
        .onKeyPress(keys: [.init("c")]) { press in
            guard press.phase == .down,
                  press.modifiers.contains(.command),
                  !viewModel.resultText.isEmpty,
                  NSPasteboard.general.string(forType: .string) != viewModel.resultText else {
                return .ignored
            }
            viewModel.copyResult()
            return .handled
        }
        .onAppear {
            inputFocused = true
            pasteboardBaseline = NSPasteboard.general.changeCount
        }
        .onReceive(NotificationCenter.default.publisher(for: .translationPanelWillReset)) { _ in
            // 每次唤起重置：清空上轮输入/译文/错误，窗口出现即空白可输入；
            // 并恢复设置中的默认方向（上一轮的临时切换不跨唤起保留，Phase 7）。
            viewModel.reset()
            viewModel.applyDefaultDirection(AppSettings().defaultDirection)
            pasteboardBaseline = NSPasteboard.general.changeCount
        }
        // 选中文字自动读取：读取到文本时填充并立即翻译（跳过 debounce）。
        .onReceive(NotificationCenter.default.publisher(for: .selectionDidRead)) { note in
            guard let selection = note.object as? String else { return }
            viewModel.translateImmediately(selection)
        }
        // 粘贴跳过 debounce：剪贴板新内容 + 输入文本较基线突变（>20 字符）
        // 视为粘贴，立即翻译而非再等 250ms（P2 性能优化）。
        .onChange(of: viewModel.inputText) { oldText, newText in
            guard pasteboardBaseline > 0,
                  NSPasteboard.general.changeCount != pasteboardBaseline,
                  abs(newText.count - oldText.count) > 20 else { return }
            // 更新基线，避免后续编辑重复触发。
            pasteboardBaseline = NSPasteboard.general.changeCount
            viewModel.translateImmediately(newText)
        }
        // 窗口复用时 onAppear 不再触发；面板每次成为 key 时重新聚焦，
        // 保证「快捷键 -> 光标已在输入框」（PRODUCT.md §2）。
        .onReceive(NotificationCenter.default.publisher(for: .translationPanelDidBecomeKey)) { _ in
            inputFocused = true
            pasteboardBaseline = NSPasteboard.general.changeCount
        }
    }

    private var directionBadge: some View {
        Menu {
            Button("自动检测（中英互译）") {
                viewModel.targetLanguageOverride = nil
            }
            Divider()
            Button("翻译成 English") {
                viewModel.targetLanguageOverride = "en"
            }
            Button("翻译成 中文") {
                viewModel.targetLanguageOverride = "zh-CN"
            }
        } label: {
            HStack(spacing: 4) {
                Text(viewModel.directionText)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.secondary.opacity(0.7))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.white.opacity(0.10), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 0.5))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("切换翻译方向")
    }

    private var closeButton: some View {
        Button(action: onClose) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.primary.opacity(0.8))
                .frame(width: 26, height: 26)
                .background(isCloseHovered ? Color.red.opacity(0.85) : Color.white.opacity(0.10), in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.16), lineWidth: 0.5))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isCloseHovered = $0 }
        .help("关闭")
    }

    /// 内容区采用类似 VS Code 的纵向分栏：原句、译文、词典卡片均可独立滚动，
    /// 分隔条可以拖动改变阅读比例。词典数据出现前只显示前两个 pane。
    private var splitContent: some View {
        GeometryReader { proxy in
            let hasDictionary = viewModel.dictionary != nil
            let dividerHeight: CGFloat = 10
            let dividerCount = hasDictionary ? 2 : 1
            let usableHeight = max(proxy.size.height - dividerHeight * CGFloat(dividerCount), 1)
            let sourceHeight = paneHeight(
                sourcePaneFraction * usableHeight,
                minimum: 86,
                maximum: usableHeight - (hasDictionary ? 86 + 72 : 86)
            )
            let translationHeight = hasDictionary
                ? paneHeight(
                    translationPaneFraction * usableHeight,
                    minimum: 86,
                    maximum: usableHeight - sourceHeight - 72
                )
                : max(usableHeight - sourceHeight, 86)
            let dictionaryHeight = hasDictionary
                ? max(usableHeight - sourceHeight - translationHeight, 72)
                : 0

            VStack(spacing: 0) {
                sourcePane
                    .frame(height: sourceHeight)

                PaneDivider {
                    sourcePaneFraction = clampedFraction(
                        sourcePaneFraction + $0 / usableHeight,
                        minimum: 86 / usableHeight,
                        maximum: (usableHeight - (hasDictionary ? 86 + 72 : 86)) / usableHeight
                    )
                }

                translationPane
                    .frame(height: translationHeight)

                if hasDictionary {
                    PaneDivider {
                        let remaining = max(usableHeight - sourceHeight, 1)
                        translationPaneFraction = clampedFraction(
                            translationPaneFraction + $0 / usableHeight,
                            minimum: 86 / usableHeight,
                            maximum: (remaining - 72) / usableHeight
                        )
                    }

                    dictionaryPane
                        .frame(height: dictionaryHeight)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private var sourcePane: some View {
        VStack(alignment: .leading, spacing: 6) {
            paneTitle("原句", systemImage: "text.alignleft")

            ZStack(alignment: .topLeading) {
                SourceTextEditor(
                    text: $viewModel.inputText,
                    isFocused: $inputFocused,
                    onCommandReturn: { viewModel.translateImmediately(viewModel.inputText) }
                )
                .padding(8)

                if viewModel.inputText.isEmpty {
                    Text("输入要翻译的文本…")
                        .font(.system(size: 19, weight: .regular, design: .rounded))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 17)
                        .padding(.vertical, 15)
                        .allowsHitTesting(false)
                }
            }
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.10), lineWidth: 0.5))
        }
    }

    private var translationPane: some View {
        VStack(alignment: .leading, spacing: 6) {
            paneTitle("译文", systemImage: "character.bubble")
            resultArea
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var dictionaryPane: some View {
        VStack(alignment: .leading, spacing: 6) {
            paneTitle("词典卡片", systemImage: "book.closed")
            if let dictionary = viewModel.dictionary {
                ScrollView {
                    WordCard(entry: dictionary, onSpeak: { viewModel.speakResult() })
                }
                .scrollIndicators(.automatic)
            }
        }
    }

    private func paneTitle(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(height: 16, alignment: .leading)
    }

    private func paneHeight(_ value: CGFloat, minimum: CGFloat, maximum: CGFloat) -> CGFloat {
        max(min(value, max(maximum, minimum)), minimum)
    }

    private func clampedFraction(_ value: CGFloat, minimum: CGFloat, maximum: CGFloat) -> CGFloat {
        min(max(value, minimum), max(maximum, minimum))
    }

    @ViewBuilder
    private var resultArea: some View {
        ScrollView {
            if viewModel.isLoading {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("翻译中…")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            } else if let error = viewModel.errorMessage {
                Text(error)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
            } else if viewModel.resultText.isEmpty {
                Text("输入后自动翻译")
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
            } else {
                resultBar
            }
        }
        .scrollIndicators(.automatic)
    }

    private var resultBar: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(viewModel.resultText)
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)

            copyButton
        }
        .padding(12)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.10), lineWidth: 0.5))
    }

    private var copyButton: some View {
        Button {
            viewModel.copyResult()
            copied = true
            copyResetTask?.cancel()
            copyResetTask = Task {
                try? await Task.sleep(for: .seconds(1.2))
                if !Task.isCancelled {
                    copied = false
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                if copied {
                    Text("已复制")
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(copied ? Color.green : Color.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.white.opacity(0.10), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .help("复制译文")
    }
}

/// 原句编辑器：使用 AppKit 的 NSTextView 保留原生编辑能力，并同时打开横向、纵向滚动。
/// 长句不会因为窗口较窄而被迫压缩到不可读；普通 Enter 换行，⌘Enter 立即翻译。
private struct SourceTextEditor: NSViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    let onCommandReturn: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, onCommandReturn: onCommandReturn)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay

        let textView = SourceTextView()
        textView.delegate = context.coordinator
        textView.onCommandReturn = onCommandReturn
        textView.string = text
        textView.font = .systemFont(ofSize: 19)
        textView.textColor = .labelColor
        textView.backgroundColor = .clear
        textView.drawsBackground = false
        textView.isRichText = false
        textView.isEditable = true
        textView.isSelectable = true
        textView.allowsUndo = true
        textView.isHorizontallyResizable = true
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.textContainerInset = NSSize(width: 2, height: 4)
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = false
        textView.textContainer?.heightTracksTextView = false
        textView.setAccessibilityLabel("原句输入框")

        scrollView.documentView = textView
        context.coordinator.textView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? SourceTextView else { return }
        context.coordinator.onCommandReturn = onCommandReturn

        if textView.string != text {
            textView.string = text
        }
        if isFocused, textView.window?.firstResponder !== textView {
            textView.window?.makeFirstResponder(textView)
        } else if !isFocused, textView.window?.firstResponder === textView {
            textView.window?.makeFirstResponder(nil)
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var textView: SourceTextView?
        var onCommandReturn: () -> Void
        private let text: Binding<String>

        init(text: Binding<String>, onCommandReturn: @escaping () -> Void) {
            self.text = text
            self.onCommandReturn = onCommandReturn
        }

        func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            if text.wrappedValue != textView.string {
                text.wrappedValue = textView.string
            }
        }

    }
}

private final class SourceTextView: NSTextView {
    var onCommandReturn: () -> Void = {}

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.keyCode == 36, modifiers.contains(.command) {
            onCommandReturn()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// 内容 pane 之间的可拖拽分隔条。拖动回调传递增量，避免几何布局刷新时重复计算。
private struct PaneDivider: View {
    let onDrag: (CGFloat) -> Void
    @State private var lastTranslation: CGFloat = 0

    var body: some View {
        Capsule()
            .fill(.white.opacity(0.18))
            .frame(width: 44, height: 3)
            .frame(maxWidth: .infinity, minHeight: 10, maxHeight: 10)
            .contentShape(Rectangle())
            .onHover { hovering in
                if hovering {
                    NSCursor.resizeUpDown.push()
                } else {
                    NSCursor.pop()
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let delta = value.translation.height - lastTranslation
                        lastTranslation = value.translation.height
                        onDrag(delta)
                    }
                    .onEnded { _ in
                        lastTranslation = 0
                    }
            )
            .accessibilityLabel("调整 pane 大小")
            .help("拖动调整区域大小")
    }
}

/// 单词词典卡片（PRODUCT.md 场景 C）：罗马音、按词性分组的释义、朗读。
/// 视觉与译文主卡片一致（简洁克制，PRODUCT.md §7）。
private struct WordCard: View {
    let entry: DictionaryEntry
    let onSpeak: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let phonetic = entry.phonetic {
                Text(phonetic)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            ForEach(entry.senses.indices, id: \.self) { index in
                let sense = entry.senses[index]
                HStack(alignment: .top, spacing: 10) {
                    Text(sense.partOfSpeech)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.white.opacity(0.10), in: Capsule())
                        .fixedSize()
                    Text(sense.meanings.prefix(4).joined(separator: "；"))
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(.primary.opacity(0.9))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            HStack {
                Spacer()
                Button(action: onSpeak) {
                    Image(systemName: "speaker.waveform.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.white.opacity(0.10), in: Capsule())
                        .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 0.5))
                }
                .buttonStyle(.plain)
                .help("朗读（系统语音）")
            }
        }
        .padding(12)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.10), lineWidth: 0.5))
    }
}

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

/// 四角缩放手柄：AppKit 原生事件循环，拖动时锚定对角。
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
        // frame 由 SwiftUI 布局设定（四角 28×28），此处不预设。
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        nil
    }

    /// 布局 frame 内全部接受事件。`hitTest` 收到的 point 与
    /// `frame` 同为父视图坐标系，直接比较即可。
    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    override func resetCursorRects() {
        // 光标切换区与命中区保持一致，避免「落在角上能拖但光标不变」。
        addCursorRect(bounds, cursor: Self.cursor(for: corner))
    }

    /// 优先使用系统原生斜向 resize cursor（私有 API），失败回落到 SF Symbol 自定义光标。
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
        let config = NSImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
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
    }

    /// 窗口 frame 与鼠标坐标均为屏幕左下角原点、y 向上。
    /// 拖动时锚定对角：上两角固定底边（origin.y 不变），
    /// 下两角固定顶边（maxY 不变）。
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

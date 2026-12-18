import AppKit
import SwiftUI

/// 翻译窗口内容（macOS 26 Liquid Glass 原生面板）。
///
/// 出现即聚焦输入框；输入带 debounce 自动翻译并自动选择中英方向；
/// 全键盘可达：↩/⌘↩ 立即翻译、⇧↩ 换行、⌘C 复制译文、⌘L 切换方向、Esc/⌘W 关闭。
struct TranslationView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.controlActiveState) private var controlActiveState

    @StateObject private var viewModel: TranslationViewModel
    /// 一次性聚焦触发计数器：仅在窗口出现或重新成为 key 时递增，避免普通重绘抢焦点。
    @State private var focusRequestID = 0
    @State private var isEditorFocused = false
    @State private var isDirectionHovered = false
    @State private var isSettingsHovered = false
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
    /// 左右布局下译文栏（左）的宽度比例。
    @AppStorage(PaneLayout.horizontalTranslationFractionKey)
    private var horizontalTranslationFraction: Double = PaneLayout.defaultHorizontalTranslationFraction
    /// 面板布局（上下/左右），来自设置页。
    @AppStorage(AppSettings.panelLayoutKey)
    private var panelLayoutRaw: String = PanelLayoutMode.vertical.rawValue
    @AppStorage(AppSettings.textSizeKey)
    private var textSizeRaw: String = TranslationTextSize.standard.rawValue
    @AppStorage(AppSettings.showKeyboardHintsKey)
    private var showKeyboardHints = true
    @AppStorage(AppSettings.showDictionaryKey)
    private var showDictionary = true

    /// 粘贴检测：面板显示时记录的剪贴板 changeCount 基线。
    /// 输入文本突变且剪贴板变化 -> 视为粘贴，跳过 debounce 立即翻译。
    @State private var pasteboardBaseline: Int = 0

    private let onClose: () -> Void

    private var textSize: TranslationTextSize {
        TranslationTextSize(rawValue: textSizeRaw) ?? .standard
    }

    /// 四角缩放手柄命中区尺寸：严格落于外边距内，不遮挡顶栏按钮。
    private static let resizeHandleSize: CGFloat = 16
    private static let outerCornerRadius: CGFloat = 24
    private static let innerCornerRadius: CGFloat = 12

    init(viewModel: TranslationViewModel, onClose: @escaping () -> Void = {}) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.onClose = onClose
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerBar

            splitContent
                .padding(.horizontal, 18)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            if showKeyboardHints {
                keyboardHintBar
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
            }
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
            viewModel.applyDefaultTarget(AppSettings().defaultTargetLanguageCode)
            pasteboardBaseline = NSPasteboard.general.changeCount
        }
        // 选中文字自动读取：读取到文本时填充并立即翻译（跳过 debounce）。
        // 只接受唤起前捕获、且用户尚未输入的结果，避免覆盖正在输入的内容。
        .onReceive(NotificationCenter.default.publisher(for: .selectionDidRead)) { note in
            guard let payload = note.object as? SelectionPayload else { return }
            viewModel.fillSelection(payload.text, capturedAt: payload.capturedAt)
        }
        // 布局切到左右时通知窗口层：过窄时自动加宽（当前中心点不变）。
        .onChange(of: panelLayoutRaw) { _, newValue in
            if newValue == PanelLayoutMode.horizontal.rawValue {
                NotificationCenter.default.post(name: .panelLayoutDidChange, object: nil)
            }
        }
        // 粘贴跳过 debounce：剪贴板新内容 + 输入文本较基线突变（>20 字符）
        // 视为粘贴，立即翻译而非再等 250ms（P2 性能优化）。
        .onChange(of: viewModel.inputText) { oldText, newText in
            guard AppSettings().pasteInstantTranslate,
                  pasteboardBaseline > 0,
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
            settingsButton
            closeButton
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .background(DragBar())
    }

    /// 方向菜单里快速访问的常用方案（每次打开菜单时现读设置，保证刚编辑的方案即时出现）。
    private var menuPresets: [TranslationPreset] { AppSettings().translationPresets }

    /// 当前默认目标语言代码（菜单标题与选中态用，现读设置含旧键迁移）。
    private var menuDefaultTargetCode: String? { AppSettings().defaultTargetLanguageCode }

    private var directionBadge: some View {
        Menu {
            directionMenuItem(
                title: menuDefaultTitle,
                isChecked: viewModel.targetLanguageOverride == nil && viewModel.sourceLanguageOverride == nil
            ) {
                // 跟随设置：目标不强制（service 按默认目标语言解析），源语言恢复自动检测。
                viewModel.sourceLanguageOverride = nil
                viewModel.targetLanguageOverride = nil
            }

            if let defaultCode = menuDefaultTargetCode {
                directionMenuItem(
                    title: "默认：\(SupportedLanguage.named(defaultCode))",
                    isChecked: viewModel.sourceLanguageOverride == nil
                        && viewModel.targetLanguageOverride == defaultCode
                ) {
                    viewModel.sourceLanguageOverride = nil
                    viewModel.targetLanguageOverride = defaultCode
                }
            }

            if !menuPresets.isEmpty {
                Divider()
                ForEach(menuPresets) { preset in
                    directionMenuItem(
                        title: preset.displayName,
                        isChecked: viewModel.sourceLanguageOverride == preset.sourceCode
                            && viewModel.targetLanguageOverride == preset.targetCode
                    ) {
                        viewModel.applyPreset(preset)
                    }
                }
            }

            Divider()
            directionMenuItem(
                title: "中文 → English",
                isChecked: viewModel.sourceLanguageOverride == nil && viewModel.targetLanguageOverride == "en"
            ) {
                viewModel.sourceLanguageOverride = nil
                viewModel.targetLanguageOverride = "en"
            }
            directionMenuItem(
                title: "English → 中文",
                isChecked: viewModel.sourceLanguageOverride == nil && viewModel.targetLanguageOverride == "zh-CN"
            ) {
                viewModel.sourceLanguageOverride = nil
                viewModel.targetLanguageOverride = "zh-CN"
            }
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

    /// 「使用默认」菜单项标题：有默认目标语言时明示译向，否则沿用中英互译说法。
    private var menuDefaultTitle: String {
        if let code = menuDefaultTargetCode {
            return "自动检测 → \(SupportedLanguage.named(code))"
        }
        return "自动检测（中英互译）"
    }

    /// 方向菜单项：选中态打勾，点击执行给定动作（override 或方案应用）。
    private func directionMenuItem(title: String, isChecked: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if isChecked {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }

    private var settingsButton: some View {
        Button {
            SettingsWindow.open()
        } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(isSettingsHovered ? .primary : .secondary)
                .frame(width: 24, height: 24)
                .background(
                    PanelSurface.controlFill(colorScheme: colorScheme, hovered: isSettingsHovered),
                    in: Circle()
                )
                .overlay(
                    Circle().stroke(PanelSurface.border(colorScheme: colorScheme), lineWidth: 0.5)
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isSettingsHovered = $0 }
        .help("设置（⌘,）")
        .accessibilityLabel("打开设置")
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

    /// 内容区分栏：按设置在上下布局（原文上、译文下）与左右布局（译文左、原文右）之间切换。
    private var splitContent: some View {
        Group {
            if panelLayoutRaw == PanelLayoutMode.horizontal.rawValue {
                horizontalSplitContent
            } else {
                verticalSplitContent
            }
        }
    }

    /// 上下布局：原文、译文、词典各自独立滚动，横分隔条支持全局坐标平滑拖拽并记忆比例。
    private var verticalSplitContent: some View {
        GeometryReader { proxy in
            let hasDictionary = showDictionary
                && (viewModel.dictionary.map { !$0.isEmpty } ?? false)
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

    /// 左右布局：左译文、右原文（竖分隔条调宽度），词典卡在下方全宽显示（固定比例高度、无拖拽）。
    private var horizontalSplitContent: some View {
        GeometryReader { proxy in
            let hasDictionary = showDictionary
                && (viewModel.dictionary.map { !$0.isEmpty } ?? false)
            let usableHeight = max(proxy.size.height, 0)
            let dictionaryHeight: CGFloat = hasDictionary
                ? min(max(usableHeight * 0.28, PaneLayout.minDictionaryHeight), max(usableHeight * 0.5, PaneLayout.minDictionaryHeight))
                : 0
            let topHeight = max(
                usableHeight - (hasDictionary ? dictionaryHeight + PaneLayout.dividerHeight : 0),
                0
            )
            let usableWidth = max(proxy.size.width - PaneLayout.dividerHeight, 0)
            let widths = PaneLayout.resolveWidths(
                usableWidth: usableWidth,
                translationFraction: horizontalTranslationFraction
            )

            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    translationPane
                        .frame(width: widths.translation)

                    PaneDivider(
                        orientation: .verticalBar,
                        currentFraction: horizontalTranslationFraction,
                        onFractionDrag: { startFraction, deltaX in
                            horizontalTranslationFraction = PaneLayout.updatedHorizontalTranslationFraction(
                                startFraction: startFraction,
                                deltaX: deltaX,
                                usableWidth: usableWidth
                            )
                        },
                        onReset: {
                            horizontalTranslationFraction = PaneLayout.defaultHorizontalTranslationFraction
                        }
                    )

                    sourcePane
                        .frame(width: widths.source)
                }
                .frame(height: topHeight)

                if hasDictionary, let dictionary = viewModel.dictionary {
                    ZStack {
                        Rectangle()
                            .fill(PanelSurface.hairline(active: false))
                            .frame(height: 0.5)
                    }
                    .frame(height: PaneLayout.dividerHeight)

                    dictionaryPane(dictionary)
                        .frame(height: dictionaryHeight)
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
                    Text("\(viewModel.inputText.count) 字")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary.opacity(0.75))
                    clearInputButton
                }
            }
            .frame(height: 20)

            ZStack(alignment: .topLeading) {
                SourceTextEditor(
                    text: $viewModel.inputText,
                    fontSize: textSize.inputFontSize,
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
                        .font(.system(size: textSize.inputFontSize, weight: .regular))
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
                .font(.system(size: textSize.outputFontSize - 1, weight: .regular))
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            ScrollView {
                Text(viewModel.resultText)
                    .font(.system(size: textSize.outputFontSize, weight: .regular))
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
        viewModel.cycleTargetOverride()
    }
}


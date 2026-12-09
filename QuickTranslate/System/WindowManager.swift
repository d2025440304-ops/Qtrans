import AppKit
import SwiftUI

/// 窗口管理器（ARCHITECTURE.md §7）。
///
/// 职责：窗口创建/复用/显示/隐藏/定位/聚焦。窗口只创建一次并复用
/// （PERFORMANCE.md §3），这是「Hotkey -> Window Visible」低延迟的关键。
@MainActor
final class WindowManager: NSObject {
    /// 单例复用的翻译面板。
    private(set) var panel: TranslationPanel?

    /// 翻译服务由组合根注入：缓存与 Provider 健康状态跟随应用生命周期。
    private let translationService: TranslationService
    private let dictionaryService: DictionaryService

    init(
        translationService: TranslationService = TranslationService(),
        dictionaryService: DictionaryService = DictionaryService()
    ) {
        self.translationService = translationService
        self.dictionaryService = dictionaryService
        super.init()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePanelLayoutChange(_:)),
            name: .panelLayoutDidChange,
            object: nil
        )
    }

    /// 性能测量：记录从触发显示到窗口真正上屏的耗时。
    /// orderFront 返回时窗口尚未绘制，因此「可见」以
    /// `NSWindow.didChangeOcclusionStateNotification` 为准。
    private var showRequestedAt: CFAbsoluteTime = 0
    /// 窗口变为 key window 的时刻可能早于可见性检查（delegate 同步触发）。
    private var inputFocusRequestedAt: CFAbsoluteTime = 0
    private var selectionTask: Task<Void, Never>?

    /// 预创建面板（不显示）。启动时调用，避免首次热键唤起时
    /// 支付面板与 NSHostingView 创建成本（PERFORMANCE.md §4 预初始化）。
    func prepare() {
        if panel == nil {
            panel = createPanel()
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    /// 显示/隐藏切换（热键调用）。
    func toggle() {
        if let panel, panel.isVisible {
            panel.orderOut(nil)
        } else {
            show()
        }
    }

    /// 显示翻译窗口。
    func show() {
        selectionTask?.cancel()
        // 必须在面板成为 key、NSApp 激活之前固定焦点元素：
        // 激活后系统焦点已转到本应用，再查就只剩面板自己。
        let selectionTarget = AppSettings().autoReadSelection
            ? SelectionReader.captureFocusedElement()
            : nil
        showRequestedAt = CFAbsoluteTimeGetCurrent()
        inputFocusRequestedAt = showRequestedAt

        if panel == nil {
            panel = createPanel()
        }
        guard let panel else { return }

        // 左右布局在窄窗口里两栏会被压到不可读：显示前先补足宽度（中心点随后由 position 保持居中）。
        widenForHorizontalLayoutIfNeeded()
        position(panel)
        // 先重置内容再显示：窗口出现即空白可输入（Spotlight 行为），
        // 避免用户看到上一轮输入与译文的闪烁。
        NotificationCenter.default.post(name: .translationPanelWillReset, object: nil)
        panel.makeKeyAndOrderFront(nil)
        if panel.isVisible {
            let elapsedMs = (CFAbsoluteTimeGetCurrent() - showRequestedAt) * 1000
            AppLogger.perf.info("Hotkey->WindowOrderedOnScreen latency: \(elapsedMs, format: .fixed(precision: 1)) ms")
        }
        NSApp.activate(ignoringOtherApps: true)
        // 显示后读取选中文字（非阻塞）：读到则交给内容层填充。
        readSelectionIntoPanel(selectionTarget)
    }

    /// 后台读取选中文字并广播给内容层。
    /// 唤起延迟不受影响（热键路径已同步完成）；读取最多等 300ms。
    private func readSelectionIntoPanel(_ target: SelectionReader.Target?) {
        guard let target else { return }
        selectionTask = Task { [weak self] in
            guard let text = await SelectionReader.selectedText(from: target),
                  !Task.isCancelled else { return }
            guard let self, !Task.isCancelled else { return }
            self.selectionTask = nil
            NotificationCenter.default.post(
                name: .selectionDidRead,
                object: SelectionPayload(text: text, capturedAt: target.capturedAt)
            )
        }
    }

    /// 关闭翻译窗口。
    func hide() {
        selectionTask?.cancel()
        selectionTask = nil
        showRequestedAt = 0
        inputFocusRequestedAt = 0
        panel?.orderOut(nil)
    }

    /// 当前是否可见。
    var isVisible: Bool { panel?.isVisible ?? false }

    // MARK: - Private

    private static let savedWidthKey = "translationPanel.width"
    private static let savedHeightKey = "translationPanel.height"
    private static let defaultPanelSize = NSSize(width: 468, height: 368)

    private func createPanel() -> TranslationPanel {
        let savedW = UserDefaults.standard.double(forKey: Self.savedWidthKey)
        let savedH = UserDefaults.standard.double(forKey: Self.savedHeightKey)
        let initialWidth = savedW >= 440 && savedW <= 1400 ? savedW : Double(Self.defaultPanelSize.width)
        let initialHeight = savedH >= 360 && savedH <= 1200 ? savedH : Double(Self.defaultPanelSize.height)
        let panel = TranslationPanel(contentRect: NSRect(x: 0, y: 0, width: initialWidth, height: initialHeight))
        panel.contentView = NSHostingView(
            rootView: TranslationView(
                viewModel: TranslationViewModel(
                    service: translationService,
                    dictionaryService: dictionaryService
                ),
                onClose: { [weak self] in
                    self?.hide()
                }
            )
        )
        panel.minSize = NSSize(width: 440, height: 360)
        panel.maxSize = NSSize(width: 1400, height: 1200)
        panel.delegate = self
        // 上屏时刻以 occlusion 状态变化为准：orderFront 只表示窗口已排序，
        // 此时内容尚未绘制，用 isVisible 记录会把指标测早（PERFORMANCE.md §5）。
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleOcclusionChange(_:)),
            name: NSWindow.didChangeOcclusionStateNotification,
            object: panel
        )
        return panel
    }

    /// 布局切到左右时收到通知：面板可见时立即补足宽度。
    @objc private func handlePanelLayoutChange(_ notification: Notification) {
        widenForHorizontalLayoutIfNeeded()
    }

    /// 左右布局的最小舒适宽度：当前窗口窄于 600 时加宽到 680，中心点不变并夹紧到屏幕可见区。
    private func widenForHorizontalLayoutIfNeeded() {
        guard AppSettings().panelLayout == .horizontal,
              let panel,
              panel.frame.width < 600 else { return }
        let targetWidth: CGFloat = 680
        var frame = panel.frame
        let delta = targetWidth - frame.width
        frame.size.width = targetWidth
        frame.origin.x -= delta / 2
        if let visible = (panel.screen ?? NSScreen.main)?.visibleFrame {
            frame.origin.x = min(max(frame.origin.x, visible.minX), max(visible.maxX - targetWidth, visible.minX))
        }
        panel.setFrame(frame, display: true)
    }

    /// 定位到鼠标所在屏幕中部偏上，类似 Spotlight。
    /// `NSScreen.main` 是「有键盘焦点的屏幕」，多屏时常与用户视线所在屏不符；
    /// 以鼠标位置为锚点选屏更符合直觉（外接屏工作流）。
    private func position(_ panel: NSPanel) {
        guard let screen = screenAtMouse() else { return }
        let visible = screen.visibleFrame
        let size = panel.frame.size
        let x = visible.midX - size.width / 2
        // 屏幕水平居中，垂直方向位于视觉中心（避免紧贴顶部菜单栏）。
        let y = visible.midY - size.height / 2 + 12
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    /// 鼠标所在的屏幕；不在任何屏幕内（罕见）时回退主屏。
    private func screenAtMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
    }
}

extension WindowManager: NSWindowDelegate {
    func windowDidResize(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              window === panel else { return }
        let size = window.frame.size
        guard size.width >= 440, size.height >= 360 else { return }
        UserDefaults.standard.set(Double(size.width), forKey: Self.savedWidthKey)
        UserDefaults.standard.set(Double(size.height), forKey: Self.savedHeightKey)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        let now = CFAbsoluteTimeGetCurrent()
        let elapsedMs = (now - inputFocusRequestedAt) * 1000
        if inputFocusRequestedAt > 0 {
            AppLogger.perf.info("Hotkey->InputFocus latency: \(elapsedMs, format: .fixed(precision: 1)) ms")
            inputFocusRequestedAt = 0
        }
    }

    /// 窗口真正可见（未被遮挡）时记录上屏延迟。
    /// orderFront 之后系统在下一次显示周期更新 occlusionState。
    @objc private func handleOcclusionChange(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              window === panel,
              window.isVisible,
              window.occlusionState.contains(.visible),
              showRequestedAt > 0 else { return }
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - showRequestedAt) * 1000
        AppLogger.perf.info("Hotkey->WindowVisible latency: \(elapsedMs, format: .fixed(precision: 1)) ms")
        showRequestedAt = 0
    }
}

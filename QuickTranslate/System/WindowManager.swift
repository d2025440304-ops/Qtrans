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

    /// 性能测量：记录从触发显示到窗口真正可见的耗时。
    private var showRequestedAt: CFAbsoluteTime = 0

    /// 预创建面板（不显示）。启动时调用，避免首次热键唤起时
    /// 支付面板与 NSHostingView 创建成本（PERFORMANCE.md §4 预初始化）。
    func prepare() {
        if panel == nil {
            panel = createPanel()
        }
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
        showRequestedAt = CFAbsoluteTimeGetCurrent()

        if panel == nil {
            panel = createPanel()
        }
        guard let panel else { return }

        position(panel)
        // 先重置内容再显示：窗口出现即空白可输入（Spotlight 行为），
        // 避免用户看到上一轮输入与译文的闪烁。
        NotificationCenter.default.post(name: .translationPanelWillReset, object: nil)
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        // 显示后读取前台应用选中文字（非阻塞）：读到则自动填充翻译。
        // 面板 nonactivating，⌘C 会发给原前台应用，不会误 copy 面板内容。
        readSelectionIntoPanel()
    }

    /// 后台读取选中文字并广播给内容层。
    /// 唤起延迟不受影响（热键路径已同步完成）；读取最多等 350ms。
    private func readSelectionIntoPanel() {
        Task { @MainActor in
            guard let selection = await SelectionReader.readSelection() else { return }
            NotificationCenter.default.post(name: .selectionDidRead, object: selection)
        }
    }

    /// 关闭翻译窗口。
    func hide() {
        panel?.orderOut(nil)
    }

    /// 当前是否可见。
    var isVisible: Bool { panel?.isVisible ?? false }

    // MARK: - Private

    private func createPanel() -> TranslationPanel {
        let panel = TranslationPanel(contentRect: NSRect(x: 0, y: 0, width: 640, height: 280))
        panel.contentView = NSHostingView(
            rootView: TranslationView { [weak self] in
                self?.hide()
            }
        )
        panel.minSize = NSSize(width: 440, height: 240)
        panel.maxSize = NSSize(width: 1400, height: 1200)
        panel.delegate = self
        return panel
    }

    /// 定位到鼠标所在屏幕中部偏上，类似 Spotlight。
    /// `NSScreen.main` 是「有键盘焦点的屏幕」，多屏时常与用户视线所在屏不符；
    /// 以鼠标位置为锚点选屏更符合直觉（外接屏工作流）。
    private func position(_ panel: NSPanel) {
        guard let screen = screenAtMouse() else { return }
        let visible = screen.visibleFrame
        let size = panel.frame.size
        let x = visible.midX - size.width / 2
        // 屏幕水平居中，垂直方向位于中部偏上。
        let y = visible.midY + size.height * 0.4
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    /// 鼠标所在的屏幕；不在任何屏幕内（罕见）时回退主屏。
    private func screenAtMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
    }
}

extension WindowManager: NSWindowDelegate {
    func windowDidBecomeKey(_ notification: Notification) {
        let now = CFAbsoluteTimeGetCurrent()
        let elapsedMs = (now - showRequestedAt) * 1000
        if showRequestedAt > 0 {
            AppLogger.perf.info("Hotkey->WindowVisible latency: \(elapsedMs, format: .fixed(precision: 1)) ms")
            showRequestedAt = 0
        }
    }
}

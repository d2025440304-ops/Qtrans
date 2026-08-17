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
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// 关闭翻译窗口。
    func hide() {
        panel?.orderOut(nil)
    }

    /// 当前是否可见。
    var isVisible: Bool { panel?.isVisible ?? false }

    // MARK: - Private

    private func createPanel() -> TranslationPanel {
        let panel = TranslationPanel(contentRect: NSRect(x: 0, y: 0, width: 640, height: 220))
        panel.contentView = NSHostingView(rootView: TranslationView())
        panel.delegate = self
        return panel
    }

    /// 定位到主屏幕（有键盘焦点的屏幕）中部偏上，类似 Spotlight。
    private func position(_ panel: NSPanel) {
        guard let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        let size = panel.frame.size
        let x = visible.midX - size.width / 2
        // 屏幕水平居中，垂直方向位于中部偏上。
        let y = visible.midY + size.height * 0.4
        panel.setFrameOrigin(NSPoint(x: x, y: y))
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

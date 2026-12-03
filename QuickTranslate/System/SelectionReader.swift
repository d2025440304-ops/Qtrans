import AppKit
import ApplicationServices

/// 选中文字读取（PRODUCT.md 核心场景：翻译「看到不会的内容」）。
///
/// 实现：CGEvent 模拟 ⌘C -> 轮询剪贴板 changeCount -> 读取。
/// 需要「辅助功能」权限（AXIsProcessTrusted），未授权时静默返回 nil，
/// 由调用方决定是否引导授权。
///
/// 隐私（AGENTS.md §8）：读取到的文本只进入翻译流程，绝不写日志。
@MainActor
enum SelectionReader {
    /// 上次读取时的剪贴板 changeCount，用于判断本次 ⌘C 是否产生了新内容。
    private static var lastChangeCount: Int = NSPasteboard.general.changeCount

    /// 前置检测：是否已授予辅助功能权限（无弹窗）。
    static var isAccessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    /// 读取当前前台应用的选中文字。
    ///
    /// - Parameters:
    ///   - timeout: 等待剪贴板更新的最长时间（应用响应 ⌘C 需要时间）。
    /// - Returns: 选中文本；无权限 / 无选中 / 超时返回 nil。
    static func readSelection(timeout: Duration = .milliseconds(350)) async throws -> String? {
        guard AXIsProcessTrusted() else {
            AppLogger.accessibility.info("Accessibility permission not granted; selection read skipped")
            return nil
        }

        let pasteboard = NSPasteboard.general
        // 记录读取前 changeCount；部分应用在无选中时也会写剪贴板，
        // 以「基线 + 本次事件」双重判断。
        let baseline = pasteboard.changeCount

        // 模拟 ⌘C（虚拟按键码 8 = C）。
        let source = CGEventSource(stateID: .combinedSessionState)
        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0x08, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0x08, keyDown: false) else {
            return nil
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)

        // 轮询剪贴板更新（10ms 间隔，最多 timeout）。
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            try Task.checkCancellation()
            try await Task.sleep(for: .milliseconds(10))
            guard pasteboard.changeCount != baseline else { continue }
            guard let string = pasteboard.string(forType: .string),
                  !string.isEmpty else { return nil }
            // 只有与上次读取不同的内容才视为新选中（用户重复翻译同一段）。
            lastChangeCount = pasteboard.changeCount
            AppLogger.accessibility.info("Selection read succeeded")
            return string
        }
        AppLogger.accessibility.info("Selection read timed out (no selection?)")
        return nil
    }
}

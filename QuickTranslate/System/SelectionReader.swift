import AppKit
import ApplicationServices

/// 选中文字载荷：文本与捕获时刻一起传递，供内容层判断是否已过期。
struct SelectionPayload: Sendable {
    let text: String
    let capturedAt: Date
}

/// 选中文字读取（PRODUCT.md 场景 B）。
///
/// 主路径：在翻译面板激活之前捕获系统焦点元素，再异步读取
/// `kAXSelectedTextAttribute`。不再模拟 ⌘C，因此不会覆盖用户剪贴板，
/// 也不依赖前台应用响应按键。
///
/// 任一步失败都静默返回 nil，不影响手动输入翻译（AGENTS.md §6）。
enum SelectionReader {
    /// 激活前捕获的焦点元素。AXUIElement 只读，跨线程使用由调用方约束。
    struct Target: @unchecked Sendable {
        let element: AXUIElement
        let capturedAt: Date
    }

    /// 是否已授予辅助功能权限（无弹窗）。
    static var isAccessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    /// 请求辅助功能授权：仅在未决定时弹系统框，已拒绝时不会重复弹。
    static func requestAccessibility() {
        // 用字面量键避免 Swift 6 对 C 全局 var 的并发检查；
        // 值与 kAXTrustedCheckOptionPrompt 一致。
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// 在 `NSApp.activate` 之前调用：固定当前焦点元素。
    /// 30ms 消息超时，避免异常应用拖慢热键唤起。
    static func captureFocusedElement() -> Target? {
        guard AXIsProcessTrusted() else {
            AppLogger.accessibility.info("Accessibility permission not granted; selection capture skipped")
            return nil
        }

        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.03)
        var focused: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(
            system, kAXFocusedUIElementAttribute as CFString, &focused
        )
        guard status == .success,
              let focused,
              CFGetTypeID(focused) == AXUIElementGetTypeID() else {
            return nil
        }
        // 类型 ID 已校验，CFTypeRef -> AXUIElement 是安全的。
        return Target(element: focused as! AXUIElement, capturedAt: Date())
    }

    /// 读取捕获元素的选中文字；超时或空选中返回 nil。
    /// AX 调用可能阻塞，放到子任务执行并限制总等待时间。
    static func selectedText(
        from target: Target,
        timeout: Duration = .milliseconds(300)
    ) async -> String? {
        await withTaskGroup(of: String?.self) { group in
            group.addTask {
                readSelectedText(target)
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    /// 同步 AX 读取（在子任务中执行）。元素消息超时限制单次阻塞上限。
    private static func readSelectedText(_ target: Target) -> String? {
        guard !Task.isCancelled else { return nil }
        AXUIElementSetMessagingTimeout(target.element, 0.25)
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(
            target.element, kAXSelectedTextAttribute as CFString, &value
        )
        guard status == .success, let text = value as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

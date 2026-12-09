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

    /// 焦点捕获的消息超时（秒）：系统级查询在慢应用（浏览器/Electron 大树）下
    /// 30ms 经常不够，是「有时读不到选区」的常见原因；快应用不受影响（毫秒级返回），
    /// 120ms 只在慢应用上多花等成功的钱，热键唤起延迟仍在可接受范围。
    static let captureMessagingTimeoutSeconds: Float = 0.12

    /// 选区读取的元素消息超时（秒）与总超时：总超时必须明显大于元素超时，
    /// 留出回程余量，否则慢一拍就被总超时判失败（旧值 250/300 余量仅 50ms，边界抖动必现）。
    static let readMessagingTimeoutSeconds: Float = 0.5
    static let readTotalTimeout: Duration = .milliseconds(600)

    /// 在 `NSApp.activate` 之前调用：固定当前焦点元素。
    static func captureFocusedElement() -> Target? {
        guard AXIsProcessTrusted() else {
            AppLogger.accessibility.info("Accessibility permission not granted; selection capture skipped")
            return nil
        }

        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, captureMessagingTimeoutSeconds)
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
        timeout: Duration = readTotalTimeout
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
    /// 主路径读 `kAXSelectedTextAttribute`；个别应用（部分浏览器/Electron 区域）
    /// 只支持选区范围属性，主路径失败时用范围参数化属性兜底，仍不碰剪贴板。
    private static func readSelectedText(_ target: Target) -> String? {
        guard !Task.isCancelled else { return nil }
        AXUIElementSetMessagingTimeout(target.element, readMessagingTimeoutSeconds)
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(
            target.element, kAXSelectedTextAttribute as CFString, &value
        )
        if status == .success, let text = value as? String {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return readSelectedTextViaRange(target.element)
    }

    /// 兜底读取：取 `kAXSelectedTextRangeAttribute` 的范围，再用
    /// `kAXStringForRangeParameterizedAttribute` 参数化属性换回文字。
    private static func readSelectedTextViaRange(_ element: AXUIElement) -> String? {
        guard !Task.isCancelled else { return nil }
        var rangeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            element, kAXSelectedTextRangeAttribute as CFString, &rangeValue
        ) == .success,
              let rangeValue,
              CFGetTypeID(rangeValue) == AXValueGetTypeID() else { return nil }
        // 类型 ID 已校验为 AXValue，与 captureFocusedElement 的处理一致。
        let axValue = unsafeDowncast(rangeValue, to: AXValue.self)
        guard AXValueGetType(axValue) == .cfRange else { return nil }
        var range = CFRange(location: 0, length: 0)
        guard AXValueGetValue(axValue, .cfRange, &range), range.length > 0 else { return nil }

        var result: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
            element, kAXStringForRangeParameterizedAttribute as CFString, rangeValue, &result
        ) == .success, let text = result as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

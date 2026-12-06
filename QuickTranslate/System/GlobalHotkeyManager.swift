import Carbon.HIToolbox
import Foundation

/// 全局热键管理（ADR-005）。
///
/// 职责（ARCHITECTURE.md §6）：注册/注销/响应热键、处理注册失败。
/// 不包含任何翻译逻辑——触发后仅调用注入的回调。
///
/// 实现：Carbon `RegisterEventHotKey`。回调在应用主线程事件循环中派发
/// （Carbon 事件在主 RunLoop 中处理），因此可直接 `MainActor.assumeIsolated`，
/// 避免额外的异步跳转，保证「Hotkey -> Window Visible」路径最短（PERFORMANCE.md §2）。
@MainActor
final class GlobalHotkeyManager {
    enum HotkeyError: Error {
        case registrationFailed(OSStatus)
    }

    /// Carbon 引用容器。C 指针释放线程安全，标记 `@unchecked Sendable`
    /// 以便 `deinit`（非隔离）读取并释放，而不破坏主线程隔离。
    private final class CarbonResources: @unchecked Sendable {
        var hotKeyRef: EventHotKeyRef?
        var eventHandler: EventHandlerRef?

        func releaseAll() {
            if let hotKeyRef {
                UnregisterEventHotKey(hotKeyRef)
                self.hotKeyRef = nil
            }
            if let eventHandler {
                RemoveEventHandler(eventHandler)
                self.eventHandler = nil
            }
        }
    }

    /// 新热键注册期间旧热键仍在生效，用独立 ID 避免互相覆盖。
    private static var nextID: UInt32 = 1

    private let resources = CarbonResources()
    private let keyCode: UInt32
    private let modifiers: UInt32
    private let onTrigger: () -> Void
    private let hotKeyID: UInt32

    init(keyCode: UInt32, modifiers: UInt32, onTrigger: @escaping () -> Void) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.onTrigger = onTrigger
        self.hotKeyID = Self.nextID
        Self.nextID &+= 1
    }

    deinit {
        resources.releaseAll()
    }

    /// 注册全局热键。失败抛出错误，不崩溃（AGENTS.md §6）。
    func register() throws {
        unregister()

        let hotKeyID = EventHotKeyID(signature: hotKeySignature, id: self.hotKeyID)
        let status = RegisterEventHotKey(
            keyCode, modifiers, hotKeyID,
            GetApplicationEventTarget(), 0, &resources.hotKeyRef
        )
        guard status == noErr else {
            throw HotkeyError.registrationFailed(status)
        }

        // 安装 Carbon 事件处理回调。
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))
        let selfPointer = Unmanaged.passUnretained(self).toOpaque()
        let handler: EventHandlerUPP = { _, event, userData in
            guard let userData else { return OSStatus(eventNotHandledErr) }
            let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
            var hotKeyID = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject),
                              EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            guard hotKeyID.signature == hotKeySignature,
                  hotKeyID.id == manager.hotKeyID else {
                return OSStatus(eventNotHandledErr)
            }
            // Carbon 事件在主线程事件循环派发，直接回主隔离上下文调用。
            MainActor.assumeIsolated {
                manager.onTrigger()
            }
            return noErr
        }

        let handlerStatus = InstallEventHandler(
            GetApplicationEventTarget(), handler, 1, &eventType, selfPointer, &resources.eventHandler
        )
        guard handlerStatus == noErr else {
            unregister()
            throw HotkeyError.registrationFailed(handlerStatus)
        }

        AppLogger.hotkey.info("Global hotkey registered")
    }

    /// 注销热键与事件处理器。
    func unregister() {
        resources.releaseAll()
    }
}

/// 热键签名（4 字节标识）。
private let hotKeySignature: OSType = {
    let chars: [UInt8] = Array("QTtk".utf8)
    return chars.enumerated().reduce(OSType(0)) { partial, element in
        partial | (OSType(element.element) << (UInt32(element.offset) * 8))
    }
}()

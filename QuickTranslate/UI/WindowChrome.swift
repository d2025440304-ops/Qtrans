import AppKit
import SwiftUI

/// 顶部拖拽条：原生 AppKit 窗口拖动，无任何视觉残留。
struct DragBar: NSViewRepresentable {
    func makeNSView(context: Context) -> DragBarView { DragBarView() }
    func updateNSView(_ view: DragBarView, context: Context) {}
}

final class DragBarView: NSView {
    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }
}

/// 四角缩放手柄：AppKit 原生事件循环，拖动时锚定对角，结束后刷新窗口阴影。
struct CornerResizeHandle: NSViewRepresentable {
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

final class CornerResizeView: NSView {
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

    /// 系统原生斜向 resize cursor（macOS 15+ 公开 API，不依赖私有 KVC）。
    private static func cursor(for corner: CornerResizeHandle.Corner) -> NSCursor {
        let position: NSCursor.FrameResizePosition
        switch corner {
        case .topLeft: position = .topLeft
        case .topRight: position = .topRight
        case .bottomLeft: position = .bottomLeft
        case .bottomRight: position = .bottomRight
        }
        return NSCursor.frameResize(position: position, directions: .all)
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

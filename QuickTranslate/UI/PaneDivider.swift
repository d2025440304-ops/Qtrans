import AppKit
import SwiftUI

/// 内容分栏之间的可拖拽分隔条。
///
/// 采用全局坐标系 + 拖拽起点比例锚定，消除局部坐标系移动引起的反馈抖动；
/// 严格配对 `NSCursor.push/pop`（含 onDisappear 清理），双击恢复默认比例。
struct PaneDivider: View {
    let currentFraction: Double
    let onFractionDrag: (_ startFraction: Double, _ deltaY: CGFloat) -> Void
    let onReset: () -> Void

    @State private var isHovering = false
    @State private var isDragging = false
    @State private var dragStartFraction: Double?
    @State private var cursorPushed = false

    var body: some View {
        let isActive = isHovering || isDragging

        ZStack {
            Rectangle()
                .fill(PanelSurface.hairline(active: isActive))
                .frame(height: 0.5)

            Capsule()
                .fill(PanelSurface.grabber(dragging: isDragging, hovering: isHovering))
                .frame(width: isActive ? 40 : 32, height: isActive ? 3.5 : 3)
        }
        .frame(
            maxWidth: .infinity,
            minHeight: PaneLayout.dividerHeight,
            maxHeight: PaneLayout.dividerHeight
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
            syncCursor()
        }
        .onTapGesture(count: 2) {
            onReset()
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    if dragStartFraction == nil {
                        dragStartFraction = currentFraction
                        isDragging = true
                        syncCursor()
                    }
                    if let start = dragStartFraction {
                        onFractionDrag(start, value.translation.height)
                    }
                }
                .onEnded { _ in
                    dragStartFraction = nil
                    isDragging = false
                    syncCursor()
                }
        )
        .onDisappear {
            if cursorPushed {
                NSCursor.pop()
                cursorPushed = false
            }
        }
        .accessibilityLabel("调整区域高度")
        .help("拖动调整区域高度，双击恢复默认")
    }

    private func syncCursor() {
        let shouldShowResize = isHovering || isDragging
        if shouldShowResize, !cursorPushed {
            NSCursor.resizeUpDown.push()
            cursorPushed = true
        } else if !shouldShowResize, cursorPushed {
            NSCursor.pop()
            cursorPushed = false
        }
    }
}

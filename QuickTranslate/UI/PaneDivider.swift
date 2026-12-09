import AppKit
import SwiftUI

/// 内容分栏之间的可拖拽分隔条。
///
/// 采用全局坐标系 + 拖拽起点比例锚定，消除局部坐标系移动引起的反馈抖动；
/// 严格配对 `NSCursor.push/pop`（含 onDisappear 清理），双击恢复默认比例。
/// 两种朝向共用同一套拖拽逻辑：横条调高度（上下布局），竖条调宽度（左右布局）。
struct PaneDivider: View {
    /// 分隔条朝向：横条分隔上下两栏，竖条分隔左右两栏。
    enum Orientation {
        case horizontalBar
        case verticalBar
    }

    var orientation: Orientation = .horizontalBar
    let currentFraction: Double
    /// 回调携带的位移沿条的拖拽轴：横条为纵向位移，竖条为横向位移。
    let onFractionDrag: (_ startFraction: Double, _ delta: CGFloat) -> Void
    let onReset: () -> Void

    @State private var isHovering = false
    @State private var isDragging = false
    @State private var dragStartFraction: Double?
    @State private var cursorPushed = false

    var body: some View {
        let isActive = isHovering || isDragging

        ZStack {
            if orientation == .verticalBar {
                Rectangle()
                    .fill(PanelSurface.hairline(active: isActive))
                    .frame(width: 0.5)

                Capsule()
                    .fill(PanelSurface.grabber(dragging: isDragging, hovering: isHovering))
                    .frame(width: isActive ? 3.5 : 3, height: isActive ? 40 : 32)
            } else {
                Rectangle()
                    .fill(PanelSurface.hairline(active: isActive))
                    .frame(height: 0.5)

                Capsule()
                    .fill(PanelSurface.grabber(dragging: isDragging, hovering: isHovering))
                    .frame(width: isActive ? 40 : 32, height: isActive ? 3.5 : 3)
            }
        }
        .frame(
            minWidth: orientation == .verticalBar ? PaneLayout.dividerHeight : nil,
            maxWidth: orientation == .verticalBar ? PaneLayout.dividerHeight : .infinity,
            minHeight: orientation == .verticalBar ? nil : PaneLayout.dividerHeight,
            maxHeight: orientation == .verticalBar ? .infinity : PaneLayout.dividerHeight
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
                        let delta = orientation == .verticalBar
                            ? value.translation.width
                            : value.translation.height
                        onFractionDrag(start, delta)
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
        .accessibilityLabel(orientation == .verticalBar ? "调整区域宽度" : "调整区域高度")
        .help(orientation == .verticalBar ? "拖动调整区域宽度，双击恢复默认" : "拖动调整区域高度，双击恢复默认")
    }

    /// 按朝向同步拖拽光标（横条上下箭头、竖条左右箭头）。
    private func syncCursor() {
        let shouldShowResize = isHovering || isDragging
        if shouldShowResize, !cursorPushed {
            if orientation == .verticalBar {
                NSCursor.resizeLeftRight.push()
            } else {
                NSCursor.resizeUpDown.push()
            }
            cursorPushed = true
        } else if !shouldShowResize, cursorPushed {
            NSCursor.pop()
            cursorPushed = false
        }
    }
}

import CoreGraphics
import PaneModel

/// Decides, from mouse events, when a window drag turns into a snap and which pane it targets.
///
/// A snap is active while all three hold: the mouse was pressed on a window, that window has
/// actually moved (so text selection or resizing inside a window does not count), and ⇧ is down.
/// ⇧ may be pressed or released at any time during the drag.
public struct DragSnapSession: Sendable {
    public private(set) var isTracking = false
    public private(set) var hasWindowMoved = false
    public private(set) var isShiftDown = false
    public private(set) var hoveredPaneID: Pane.ID?

    public init() {}

    public var isSnapping: Bool {
        isTracking && hasWindowMoved && isShiftDown
    }

    /// The mouse was pressed on a window.
    public mutating func begin() {
        self = DragSnapSession()
        isTracking = true
    }

    /// The mouse moved or a modifier changed. `point` is in pane space.
    public mutating func update(point: CGPoint, isShiftDown shift: Bool, windowMoved: Bool, panes: [Pane]) {
        guard isTracking else { return }
        hasWindowMoved = hasWindowMoved || windowMoved
        isShiftDown = shift
        hoveredPaneID = isSnapping ? Snapping.pane(at: point, in: panes)?.id : nil
    }

    /// The mouse was released. Returns the pane to snap the window into, if any.
    public mutating func end(point: CGPoint, isShiftDown shift: Bool, panes: [Pane]) -> Pane? {
        defer { cancel() }
        update(point: point, isShiftDown: shift, windowMoved: false, panes: panes)
        guard isSnapping, let id = hoveredPaneID else { return nil }
        return panes.first { $0.id == id }
    }

    public mutating func cancel() {
        self = DragSnapSession()
    }
}

/// Starting arrangements, used until the editor exists.
public enum PaneTemplates {
    /// Two panes splitting `bounds` into left and right halves.
    public static func halves(in bounds: PaneRect, step: Double) -> [PaneRect] {
        let middle = Snapping.toGrid(bounds.x + bounds.width / 2, step: step)
        return [
            PaneRect(x: bounds.x, y: bounds.y, width: middle - bounds.x, height: bounds.height),
            PaneRect(x: middle, y: bounds.y, width: bounds.maxX - middle, height: bounds.height),
        ]
    }

    /// The frame for a new pane: half the size of `bounds`, cascading down and to the right
    /// by two grid steps per existing pane, and wrapping back before it leaves `bounds`.
    public static func cascade(index: Int, in bounds: PaneRect, step: Double) -> PaneRect {
        let width = Snapping.toGrid(bounds.width / 2, step: step)
        let height = Snapping.toGrid(bounds.height / 2, step: step)
        let offset = max(step, 1) * 2
        let room = max(0, min(bounds.width - width, bounds.height - height))
        let slots = max(1, Int(room / offset) + 1)
        let shift = Double(index % slots) * offset
        return PaneRect(
            x: Snapping.toGrid(bounds.x + shift, step: step),
            y: Snapping.toGrid(bounds.y + shift, step: step),
            width: width,
            height: height
        )
    }
}

import CoreGraphics

/// The Accessibility writes that take a window from one frame to another, in order.
///
/// Position and size are separate AX attributes, so every write the target app applies can show
/// on screen as its own frame. The plan writes only what differs, and orders the two writes so that
/// the frame in between is shown as briefly as possible and is never one the system has altered:
///
/// - Size first, when the new size still fits on the display where the window is. The app redraws
///   at the new size while the window stays where it was dropped; the move that follows is applied by
///   the window server at once, so the in-between frame lasts only that one write.
/// - Position first, otherwise. macOS shrinks a window whose new size would reach past the display's
///   edge, so a size written where it does not fit comes out wrong and needs another write. The
///   window server does not hold back a move, and at the target origin the target size fits.
public enum FrameChange {
    public enum Step: Equatable, Sendable {
        case position
        case size
    }

    /// Frames closer than this, in points, count as equal. AX reports whole points for most apps,
    /// while scaled panes can land on fractions.
    public static let tolerance: CGFloat = 1

    /// The writes that take a window at `current` to `target` on a display whose frame is `display`
    /// (all in the same global coordinates).
    public static func steps(from current: CGRect, to target: CGRect, display: CGRect) -> [Step] {
        let moves = !sameOrigin(current, target)
        let resizes = !sameSize(current, target)
        switch (moves, resizes) {
        case (false, false):
            return []
        case (true, false):
            return [.position]
        case (false, true):
            return [.size]
        case (true, true):
            let resizedInPlace = CGRect(origin: current.origin, size: target.size)
            return fits(resizedInPlace, in: display) ? [.size, .position] : [.position, .size]
        }
    }

    /// What is still wrong after the planned writes, as writes to repeat once.
    /// Position goes first: at the target origin the target size fits, so the size is not pushed back.
    public static func corrections(actual: CGRect, target: CGRect) -> [Step] {
        var steps: [Step] = []
        if !sameOrigin(actual, target) { steps.append(.position) }
        if !sameSize(actual, target) { steps.append(.size) }
        return steps
    }

    public static func sameOrigin(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < tolerance && abs(a.minY - b.minY) < tolerance
    }

    public static func sameSize(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.width - b.width) < tolerance && abs(a.height - b.height) < tolerance
    }

    private static func fits(_ rect: CGRect, in display: CGRect) -> Bool {
        display.insetBy(dx: -tolerance, dy: -tolerance).contains(rect)
    }
}

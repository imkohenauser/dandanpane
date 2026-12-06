import CoreGraphics
import PaneModel

/// Conversions between the coordinate spaces DanDanPane deals with.
///
/// - AppKit (`NSScreen.frame`): origin at the bottom-left of the primary display, y up.
/// - Quartz / Accessibility (`AXPosition`): origin at the top-left of the primary display, y down.
/// - Pane space (`PaneRect`): origin at the top-left of one display, y down.
public enum ScreenSpace {
    /// Flips a rect between AppKit and Quartz global coordinates.
    /// The conversion is its own inverse.
    public static func flip(_ rect: CGRect, primaryDisplayHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.minX,
            y: primaryDisplayHeight - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    /// Converts a pane rect to Quartz global coordinates.
    /// - Parameter displayFrame: the display's frame in Quartz global coordinates.
    public static func globalRect(for pane: PaneRect, displayFrame: CGRect) -> CGRect {
        CGRect(
            x: displayFrame.minX + pane.x,
            y: displayFrame.minY + pane.y,
            width: pane.width,
            height: pane.height
        )
    }

    /// Converts a point in Quartz global coordinates to pane space of a display.
    public static func panePoint(_ point: CGPoint, displayFrame: CGRect) -> CGPoint {
        CGPoint(x: point.x - displayFrame.minX, y: point.y - displayFrame.minY)
    }
}

/// Snapping used while dragging windows and editing panes.
public enum Snapping {
    /// Keeps `rect` below a top inset such as the menu bar. The part above the inset is cut
    /// off and the bottom edge stays; a rect entirely above the inset moves down instead.
    /// macOS does not let windows overlap the menu bar, so a pane reaching into it would leave the
    /// snapped window shifted down and too tall.
    public static func belowTopInset(_ rect: PaneRect, inset: Double) -> PaneRect {
        guard inset > 0, rect.y < inset else { return rect }
        if rect.maxY - inset >= 1 {
            return PaneRect(x: rect.x, y: inset, width: rect.width, height: rect.maxY - inset)
        }
        return PaneRect(x: rect.x, y: inset, width: rect.width, height: rect.height)
    }

    /// Rounds `value` to the nearest multiple of `step`.
    public static func toGrid(_ value: Double, step: Double) -> Double {
        guard step > 0 else { return value }
        return (value / step).rounded() * step
    }

    /// Snaps every edge of `rect` to the grid, keeping width and height at least one step.
    public static func toGrid(_ rect: PaneRect, step: Double) -> PaneRect {
        guard step > 0 else { return rect }
        let minX = toGrid(rect.x, step: step)
        let minY = toGrid(rect.y, step: step)
        let maxX = max(toGrid(rect.maxX, step: step), minX + step)
        let maxY = max(toGrid(rect.maxY, step: step), minY + step)
        return PaneRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// Returns the nearest candidate within `threshold` of `value`, or `value` itself.
    public static func toNearest(_ value: Double, candidates: [Double], threshold: Double) -> Double {
        var best = value
        var bestDistance = threshold
        for candidate in candidates {
            let distance = abs(candidate - value)
            if distance <= bestDistance {
                best = candidate
                bestDistance = distance
            }
        }
        return best
    }

    /// The pane under `point` (pane space). Later panes are drawn on top, so they win.
    public static func pane(at point: CGPoint, in panes: [Pane]) -> Pane? {
        panes.last { $0.frame.contains(x: point.x, y: point.y) }
    }
}

/// Points ↔ pixels for the editor's pt / px switch.
public enum Units {
    public static func pixels(fromPoints points: Double, scale: Double) -> Double {
        points * scale
    }

    public static func points(fromPixels pixels: Double, scale: Double) -> Double {
        guard scale > 0 else { return pixels }
        return pixels / scale
    }
}

/// Scales pane coordinates proportionally when a layout is used on a display whose size differs
/// from the layout's `referenceSize`.
public enum PaneScaling {
    /// Whether `referenceSize` and `targetSize` differ in integer points.
    public static func needsScaling(from referenceSize: PaneSize, to targetSize: PaneSize) -> Bool {
        guard referenceSize.isValid, targetSize.isValid else { return false }
        return referenceSize.width.rounded() != targetSize.width.rounded()
            || referenceSize.height.rounded() != targetSize.height.rounded()
    }

    /// Scales a pane rect proportionally, rounding each edge (`minX`, `minY`, `maxX`, `maxY`)
    /// to integer points so adjacent panes stay flush without 1 pt gaps or overlaps.
    public static func scale(
        _ rect: PaneRect,
        from referenceSize: PaneSize,
        to targetSize: PaneSize
    ) -> PaneRect {
        guard referenceSize.isValid, targetSize.isValid else {
            return rect.rounded()
        }
        guard needsScaling(from: referenceSize, to: targetSize) else {
            return rect.rounded()
        }
        let scaleX = targetSize.width / referenceSize.width
        let scaleY = targetSize.height / referenceSize.height

        let minX = (rect.x * scaleX).rounded()
        let minY = (rect.y * scaleY).rounded()
        let maxX = max((rect.maxX * scaleX).rounded(), minX + 1)
        let maxY = max((rect.maxY * scaleY).rounded(), minY + 1)
        return PaneRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// Returns the layout's panes scaled for `targetSize`.
    public static func scaledPanes(for layout: PaneLayout, targetSize: PaneSize) -> [Pane] {
        guard needsScaling(from: layout.referenceSize, to: targetSize) else {
            return layout.panes
        }
        return layout.panes.map { pane in
            var copy = pane
            copy.frame = scale(pane.frame, from: layout.referenceSize, to: targetSize)
            return copy
        }
    }
}

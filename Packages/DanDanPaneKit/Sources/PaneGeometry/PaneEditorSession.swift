import CoreGraphics
import Foundation
import PaneModel

/// The eight resize handles on a selected pane in the editor.
public enum ResizeHandle: String, CaseIterable, Hashable, Sendable {
    case topLeft
    case top
    case topRight
    case left
    case right
    case bottomLeft
    case bottom
    case bottomRight

    public var affectsLeft: Bool {
        self == .topLeft || self == .left || self == .bottomLeft
    }

    public var affectsRight: Bool {
        self == .topRight || self == .right || self == .bottomRight
    }

    public var affectsTop: Bool {
        self == .topLeft || self == .top || self == .topRight
    }

    public var affectsBottom: Bool {
        self == .bottomLeft || self == .bottom || self == .bottomRight
    }

    /// Normalized position `(0...1, 0...1)` inside the pane's bounding box.
    public var unitPoint: CGPoint {
        let x: Double = affectsLeft ? 0 : (affectsRight ? 1 : 0.5)
        let y: Double = affectsTop ? 0 : (affectsBottom ? 1 : 0.5)
        return CGPoint(x: x, y: y)
    }
}

/// Snapping and clamping operations used while moving, resizing, or drawing panes in the editor.
public enum EditorSnapping {
    /// Minimum width and height of a pane in points.
    public static let minimumSize = PaneSize(width: 80, height: 60)

    /// Distance in points within which edges snap to other panes or screen edges.
    public static let defaultThreshold: Double = 8

    /// Available grid pitch presets in points.
    public static let gridPitchOptions: [Double] = [10, 20, 40, 50]

    /// Moves `initial` by `(deltaX, deltaY)` with optional edge and grid snapping, clamped to `screenSize`
    /// below `topInset` (the menu bar).
    public static func moved(
        _ initial: PaneRect,
        deltaX: Double,
        deltaY: Double,
        grid: Grid,
        otherPanes: [Pane],
        screenSize: PaneSize,
        topInset: Double = 0,
        threshold: Double = defaultThreshold
    ) -> PaneRect {
        let width = min(max(initial.width.rounded(), minimumSize.width), max(screenSize.width, minimumSize.width))
        let height = min(max(initial.height.rounded(), minimumSize.height), max(screenSize.height - topInset, minimumSize.height))

        let rawX = initial.x + deltaX
        let rawY = initial.y + deltaY

        let xCandidates = horizontalCandidates(otherPanes: otherPanes, screenSize: screenSize)
        let yCandidates = verticalCandidates(otherPanes: otherPanes, screenSize: screenSize, topInset: topInset)

        let snappedX = snapOrigin(
            rawOrigin: rawX,
            span: width,
            grid: grid,
            candidates: xCandidates,
            threshold: threshold
        )
        let snappedY = snapOrigin(
            rawOrigin: rawY,
            span: height,
            grid: grid,
            candidates: yCandidates,
            threshold: threshold
        )

        let maxOriginX = max(0, screenSize.width - width)
        let maxOriginY = max(topInset, screenSize.height - height)
        let clampedX = min(max(snappedX, 0), maxOriginX).rounded()
        let clampedY = min(max(snappedY, topInset), maxOriginY).rounded()

        return PaneRect(x: clampedX, y: clampedY, width: width, height: height)
    }

    /// Resizes `initial` from `handle` by `(deltaX, deltaY)` with optional edge and grid snapping.
    public static func resized(
        _ initial: PaneRect,
        handle: ResizeHandle,
        deltaX: Double,
        deltaY: Double,
        grid: Grid,
        otherPanes: [Pane],
        screenSize: PaneSize,
        topInset: Double = 0,
        threshold: Double = defaultThreshold
    ) -> PaneRect {
        let xCandidates = horizontalCandidates(otherPanes: otherPanes, screenSize: screenSize)
        let yCandidates = verticalCandidates(otherPanes: otherPanes, screenSize: screenSize, topInset: topInset)

        var minX = initial.x
        var maxX = initial.maxX
        var minY = initial.y
        var maxY = initial.maxY

        if handle.affectsLeft {
            let proposed = snapEdge(initial.x + deltaX, grid: grid, candidates: xCandidates, threshold: threshold)
            minX = min(max(proposed, 0), maxX - minimumSize.width)
        }
        if handle.affectsRight {
            let proposed = snapEdge(initial.maxX + deltaX, grid: grid, candidates: xCandidates, threshold: threshold)
            maxX = max(min(proposed, screenSize.width), minX + minimumSize.width)
        }
        if handle.affectsTop {
            let proposed = snapEdge(initial.y + deltaY, grid: grid, candidates: yCandidates, threshold: threshold)
            minY = min(max(proposed, topInset), maxY - minimumSize.height)
        }
        if handle.affectsBottom {
            let proposed = snapEdge(initial.maxY + deltaY, grid: grid, candidates: yCandidates, threshold: threshold)
            maxY = max(min(proposed, screenSize.height), minY + minimumSize.height)
        }

        let rMinX = minX.rounded()
        let rMinY = minY.rounded()
        let rMaxX = max(maxX.rounded(), rMinX + minimumSize.width)
        let rMaxY = max(maxY.rounded(), rMinY + minimumSize.height)

        return PaneRect(x: rMinX, y: rMinY, width: rMaxX - rMinX, height: rMaxY - rMinY)
    }

    /// Computes a snapped rect drawn between `anchor` and `current` on the empty canvas.
    public static func drawn(
        from anchor: CGPoint,
        to current: CGPoint,
        grid: Grid,
        otherPanes: [Pane],
        screenSize: PaneSize,
        topInset: Double = 0,
        threshold: Double = defaultThreshold
    ) -> PaneRect {
        let xCandidates = horizontalCandidates(otherPanes: otherPanes, screenSize: screenSize)
        let yCandidates = verticalCandidates(otherPanes: otherPanes, screenSize: screenSize, topInset: topInset)

        let x1 = clampCoordinate(
            snapEdge(anchor.x, grid: grid, candidates: xCandidates, threshold: threshold),
            limit: screenSize.width
        )
        let y1 = clampCoordinate(
            snapEdge(anchor.y, grid: grid, candidates: yCandidates, threshold: threshold),
            lower: topInset,
            limit: screenSize.height
        )
        let x2 = clampCoordinate(
            snapEdge(current.x, grid: grid, candidates: xCandidates, threshold: threshold),
            limit: screenSize.width
        )
        let y2 = clampCoordinate(
            snapEdge(current.y, grid: grid, candidates: yCandidates, threshold: threshold),
            lower: topInset,
            limit: screenSize.height
        )

        let minX = min(x1, x2).rounded()
        let minY = min(y1, y2).rounded()
        let maxX = max(x1, x2).rounded()
        let maxY = max(y1, y2).rounded()

        return PaneRect(
            x: minX,
            y: minY,
            width: max(0, maxX - minX),
            height: max(0, maxY - minY)
        )
    }

    /// Clamps an explicitly entered rect (e.g. from the inspector fields) to valid integer points inside
    /// `screenSize`, below `topInset` (the menu bar).
    public static func clamped(_ rect: PaneRect, in screenSize: PaneSize, topInset: Double = 0) -> PaneRect {
        let maxWidth = max(screenSize.width, minimumSize.width)
        let maxHeight = max(screenSize.height - topInset, minimumSize.height)
        let width = min(max(rect.width.rounded(), minimumSize.width), maxWidth)
        let height = min(max(rect.height.rounded(), minimumSize.height), maxHeight)
        let x = min(max(rect.x.rounded(), 0), max(0, screenSize.width - width))
        let y = min(max(rect.y.rounded(), topInset), max(topInset, screenSize.height - height))
        return PaneRect(x: x, y: y, width: width, height: height)
    }

    private static func horizontalCandidates(otherPanes: [Pane], screenSize: PaneSize) -> [Double] {
        var values: [Double] = [0, screenSize.width]
        for pane in otherPanes {
            values.append(pane.frame.x)
            values.append(pane.frame.maxX)
        }
        return values
    }

    private static func verticalCandidates(otherPanes: [Pane], screenSize: PaneSize, topInset: Double) -> [Double] {
        var values: [Double] = [topInset, screenSize.height]
        for pane in otherPanes {
            values.append(pane.frame.y)
            values.append(pane.frame.maxY)
        }
        return values
    }

    private static func nearestMatch(_ value: Double, candidates: [Double], threshold: Double) -> Double? {
        var best: Double?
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

    private static func snapOrigin(
        rawOrigin: Double,
        span: Double,
        grid: Grid,
        candidates: [Double],
        threshold: Double
    ) -> Double {
        if grid.snapsToPanesAndEdges {
            let leadingMatch = nearestMatch(rawOrigin, candidates: candidates, threshold: threshold)
            let trailingMatch = nearestMatch(rawOrigin + span, candidates: candidates, threshold: threshold).map { $0 - span }

            switch (leadingMatch, trailingMatch) {
            case let (lead?, trail?):
                return abs(lead - rawOrigin) <= abs(trail - rawOrigin) ? lead : trail
            case let (lead?, nil):
                return lead
            case let (nil, trail?):
                return trail
            case (nil, nil):
                break
            }
        }

        if grid.snapsToGrid {
            return Snapping.toGrid(rawOrigin, step: grid.size)
        }

        return rawOrigin
    }

    private static func snapEdge(
        _ value: Double,
        grid: Grid,
        candidates: [Double],
        threshold: Double
    ) -> Double {
        if grid.snapsToPanesAndEdges, let match = nearestMatch(value, candidates: candidates, threshold: threshold) {
            return match
        }
        if grid.snapsToGrid {
            return Snapping.toGrid(value, step: grid.size)
        }
        return value
    }

    private static func clampCoordinate(_ value: Double, lower: Double = 0, limit: Double) -> Double {
        min(max(value, lower), max(lower, limit))
    }
}

/// Pure state machine for one layout editing session.
///
/// Editing always operates on a working copy of a single layout in the current display's
/// point space; changes are persisted only when `commit()` is saved by the caller.
public struct PaneEditorSession: Equatable, Sendable {
    public let isNewLayout: Bool
    public let displaySize: PaneSize
    /// Height of the menu bar at the top of the display. Panes stay below it.
    public let topInset: Double
    /// True when the layout was authored on a differently sized display and scaled for this session.
    public let isScaled: Bool
    public let baselineLayout: PaneLayout
    public private(set) var workingLayout: PaneLayout
    public private(set) var selectedPaneID: Pane.ID?

    private init(
        isNewLayout: Bool,
        displaySize: PaneSize,
        topInset: Double,
        isScaled: Bool,
        baselineLayout: PaneLayout,
        workingLayout: PaneLayout,
        selectedPaneID: Pane.ID?
    ) {
        self.isNewLayout = isNewLayout
        self.displaySize = displaySize
        self.topInset = topInset
        self.isScaled = isScaled
        self.baselineLayout = baselineLayout
        self.workingLayout = workingLayout
        self.selectedPaneID = selectedPaneID
    }

    /// Opens an existing layout for editing on `displaySize`. Panes reaching into the menu bar
    /// (`topInset`) are trimmed to start below it, keeping their bottom edge.
    public static func editing(layout: PaneLayout, displaySize: PaneSize, topInset: Double = 0) -> PaneEditorSession {
        let isScaled = PaneScaling.needsScaling(from: layout.referenceSize, to: displaySize)
        var working = layout
        if isScaled {
            working.panes = PaneScaling.scaledPanes(for: layout, targetSize: displaySize)
            working.referenceSize = displaySize
        }
        for index in working.panes.indices {
            working.panes[index].frame = Snapping.belowTopInset(working.panes[index].frame, inset: topInset)
        }
        return PaneEditorSession(
            isNewLayout: false,
            displaySize: displaySize,
            topInset: topInset,
            isScaled: isScaled,
            baselineLayout: working,
            workingLayout: working,
            selectedPaneID: working.panes.last?.id
        )
    }

    /// Opens an existing layout and immediately adds one uncommitted pane.
    public static func addingPane(
        to layout: PaneLayout,
        visibleBounds: PaneRect,
        displaySize: PaneSize
    ) -> PaneEditorSession {
        var session = editing(layout: layout, displaySize: displaySize, topInset: visibleBounds.y)
        session.addPane(in: visibleBounds)
        return session
    }

    /// Opens a brand-new empty layout named "名称未設定".
    public static func creatingNew(displaySize: PaneSize, topInset: Double = 0) -> PaneEditorSession {
        let layout = PaneLayout(
            name: "名称未設定",
            referenceSize: displaySize,
            panes: []
        )
        return PaneEditorSession(
            isNewLayout: true,
            displaySize: displaySize,
            topInset: topInset,
            isScaled: false,
            baselineLayout: layout,
            workingLayout: layout,
            selectedPaneID: nil
        )
    }

    /// Whether cancelling should ask the user before discarding changes.
    public var hasUnsavedChanges: Bool {
        workingLayout != baselineLayout
    }

    public var selectedPaneIndex: Int? {
        guard let id = selectedPaneID else { return nil }
        return workingLayout.panes.firstIndex { $0.id == id }
    }

    public var selectedPane: Pane? {
        guard let index = selectedPaneIndex else { return nil }
        return workingLayout.panes[index]
    }

    public mutating func selectPane(_ id: Pane.ID?) {
        guard let id else {
            selectedPaneID = nil
            return
        }
        if workingLayout.panes.contains(where: { $0.id == id }) {
            selectedPaneID = id
        }
    }

    @discardableResult
    public mutating func addPane(in visibleBounds: PaneRect) -> Pane {
        let raw = PaneTemplates.cascade(
            index: workingLayout.panes.count,
            in: visibleBounds,
            step: workingLayout.grid.size
        )
        let clamped = EditorSnapping.clamped(raw, in: displaySize, topInset: topInset)
        let added = workingLayout.addPane(frame: clamped)
        selectedPaneID = added.id
        return added
    }

    @discardableResult
    public mutating func addPane(frame: PaneRect) -> Pane {
        let clamped = EditorSnapping.clamped(frame, in: displaySize, topInset: topInset)
        let added = workingLayout.addPane(frame: clamped)
        selectedPaneID = added.id
        return added
    }

    @discardableResult
    public mutating func duplicateSelectedPane() -> Pane? {
        guard let pane = selectedPane else { return nil }
        let offset = max(workingLayout.grid.size, 20)
        let shifted = PaneRect(
            x: pane.frame.x + offset,
            y: pane.frame.y + offset,
            width: pane.frame.width,
            height: pane.frame.height
        )
        let clamped = EditorSnapping.clamped(shifted, in: displaySize, topInset: topInset)
        // A duplicate is a copy: it keeps the source pane's colour, not the next one in the cycle.
        let duplicate = Pane(name: pane.name, color: pane.color, frame: clamped)
        workingLayout.panes.append(duplicate)
        selectedPaneID = duplicate.id
        return duplicate
    }

    /// Moves a pane to `destination` in the stacking order and selects it. Later panes are drawn
    /// on top, so a higher index brings the pane forward. The destination is clamped to the list.
    public mutating func reorderPane(id: Pane.ID, to destination: Int) {
        guard let source = workingLayout.panes.firstIndex(where: { $0.id == id }) else { return }
        let target = min(max(destination, 0), workingLayout.panes.count - 1)
        selectedPaneID = id
        guard source != target else { return }
        let pane = workingLayout.panes.remove(at: source)
        workingLayout.panes.insert(pane, at: target)
    }

    public mutating func deleteSelectedPane() {
        guard let index = selectedPaneIndex else { return }
        workingLayout.panes.remove(at: index)
        if workingLayout.panes.isEmpty {
            selectedPaneID = nil
        } else {
            let nextIndex = min(index, workingLayout.panes.count - 1)
            selectedPaneID = workingLayout.panes[nextIndex].id
        }
    }

    public mutating func updateSelectedPaneName(_ name: String) {
        guard let index = selectedPaneIndex else { return }
        workingLayout.panes[index].name = name
    }

    public mutating func updateSelectedPaneColor(_ color: PaneColor) {
        guard let index = selectedPaneIndex else { return }
        let pane = workingLayout.panes[index]
        // A pane still carrying its default name (the colour's name) follows the new colour,
        // so the label never says 青 on a yellow pane. A name the user typed is kept.
        if pane.name == pane.color.displayName {
            workingLayout.panes[index].name = color.displayName
        }
        workingLayout.panes[index].color = color
    }

    public mutating func updateSelectedPaneFrame(_ frame: PaneRect) {
        guard let index = selectedPaneIndex else { return }
        workingLayout.panes[index].frame = EditorSnapping.clamped(frame, in: displaySize, topInset: topInset)
    }

    public mutating func updatePaneFrame(id: Pane.ID, frame: PaneRect) {
        guard let index = workingLayout.panes.firstIndex(where: { $0.id == id }) else { return }
        workingLayout.panes[index].frame = EditorSnapping.clamped(frame, in: displaySize, topInset: topInset)
    }

    public mutating func nudgeSelectedPane(dx: Double, dy: Double) {
        guard let index = selectedPaneIndex else { return }
        let current = workingLayout.panes[index].frame
        let moved = PaneRect(
            x: current.x + dx,
            y: current.y + dy,
            width: current.width,
            height: current.height
        )
        workingLayout.panes[index].frame = EditorSnapping.clamped(moved, in: displaySize, topInset: topInset)
    }

    public mutating func updateLayoutName(_ name: String) {
        workingLayout.name = name
    }

    public mutating func setGridSize(_ size: Double) {
        guard size > 0 else { return }
        workingLayout.grid.size = size
    }

    public mutating func setSnapsToGrid(_ enabled: Bool) {
        workingLayout.grid.snapsToGrid = enabled
    }

    public mutating func setSnapsToPanesAndEdges(_ enabled: Bool) {
        workingLayout.grid.snapsToPanesAndEdges = enabled
    }

    public mutating func setUnit(_ unit: LengthUnit) {
        workingLayout.unit = unit
    }

    /// Produces the finalized layout to save to `LayoutDocument`.
    public func commit() -> PaneLayout {
        var result = workingLayout
        let trimmedName = result.name.trimmingCharacters(in: .whitespacesAndNewlines)
        result.name = trimmedName.isEmpty ? "名称未設定" : trimmedName
        result.referenceSize = displaySize
        result.panes = result.panes.map { pane in
            var copy = pane
            copy.frame = copy.frame.rounded()
            return copy
        }
        return result
    }
}

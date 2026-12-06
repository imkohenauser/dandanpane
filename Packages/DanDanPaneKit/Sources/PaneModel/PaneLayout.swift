import Foundation

/// Identifies a display in persisted layouts and active assignments.
public enum DisplayKey {
    /// Fallback identifier when a hardware display UUID is not available.
    public static let primary = "primary"
}

/// A display size in points, recorded when a layout is authored.
public struct PaneSize: Codable, Hashable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public var isValid: Bool {
        width > 0 && height > 0
    }

    /// Default reference display size (14-inch MacBook Pro default scaled resolution).
    public static let viReference = PaneSize(width: 1512, height: 982)
}

/// A rectangle in points, origin at the top-left of its display, y growing downward.
/// This matches the X / Y / W / H shown in the editor.
public struct PaneRect: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var maxX: Double { x + width }
    public var maxY: Double { y + height }

    public func contains(x px: Double, y py: Double) -> Bool {
        px >= x && px < maxX && py >= y && py < maxY
    }

    /// Rounds all four edges to integer points so adjacent panes stay flush.
    public func rounded() -> PaneRect {
        let minX = x.rounded()
        let minY = y.rounded()
        let right = max(maxX.rounded(), minX + 1)
        let bottom = max(maxY.rounded(), minY + 1)
        return PaneRect(x: minX, y: minY, width: right - minX, height: bottom - minY)
    }
}

/// One pane (枠) of a layout.
public struct Pane: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var color: PaneColor
    public var frame: PaneRect

    public init(id: UUID = UUID(), name: String, color: PaneColor, frame: PaneRect) {
        self.id = id
        self.name = name
        self.color = color
        self.frame = frame.rounded()
    }
}

/// Unit shown for measurements in the editor.
public enum LengthUnit: String, Codable, CaseIterable, Sendable {
    case pt
    case px
}

/// Grid used while editing panes.
public struct Grid: Codable, Hashable, Sendable {
    /// Grid pitch in points.
    public var size: Double
    /// Snap pane edges to the grid while editing.
    public var snapsToGrid: Bool
    /// Snap pane edges to other panes and to the screen edges while editing.
    public var snapsToPanesAndEdges: Bool

    public init(size: Double = 20, snapsToGrid: Bool = true, snapsToPanesAndEdges: Bool = true) {
        self.size = size
        self.snapsToGrid = snapsToGrid
        self.snapsToPanesAndEdges = snapsToPanesAndEdges
    }
}

/// A saved arrangement of panes belonging to a display.
/// Coordinates are scaled proportionally when used on a display of a different size.
public struct PaneLayout: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    /// Display size in points when this layout's coordinates were authored.
    public var referenceSize: PaneSize
    public var panes: [Pane]
    public var grid: Grid
    public var unit: LengthUnit

    public init(
        id: UUID = UUID(),
        name: String,
        referenceSize: PaneSize = .viReference,
        panes: [Pane] = [],
        grid: Grid = Grid(),
        unit: LengthUnit = .pt
    ) {
        self.id = id
        self.name = name
        self.referenceSize = referenceSize
        self.panes = panes
        self.grid = grid
        self.unit = unit
    }

    /// Adds a pane with the next colour in order. The default name is the colour's name.
    @discardableResult
    public mutating func addPane(frame: PaneRect, name: String? = nil) -> Pane {
        let color = PaneColor.forIndex(panes.count)
        let pane = Pane(
            name: name ?? color.displayName,
            color: color,
            frame: frame.rounded()
        )
        panes.append(pane)
        return pane
    }
}

/// Built-in default layouts.
public enum DefaultLayouts {
    /// Initial layout "カスケード":
    /// five panes in the five colours, 960×600 pt shifted by (+64, +56) on a 1512×982 reference display.
    public static func cascade() -> PaneLayout {
        var layout = PaneLayout(
            name: "カスケード",
            referenceSize: .viReference
        )
        let baseX = 144.0
        let baseY = 88.0
        let stepX = 64.0
        let stepY = 56.0
        let width = 960.0
        let height = 600.0

        for index in 0..<PaneColor.allCases.count {
            let frame = PaneRect(
                x: baseX + Double(index) * stepX,
                y: baseY + Double(index) * stepY,
                width: width,
                height: height
            )
            layout.addPane(frame: frame)
        }
        return layout
    }
}

/// The layouts of one display (monitor). Each display has its own list.
public struct DisplayLayouts: Codable, Hashable, Sendable {
    /// The display's name when last seen, e.g. "LG HDR 4K". For people reading the file and future UI.
    public var name: String
    public var layouts: [PaneLayout]
    /// The layout ⇧-drag snaps to on this display. Nil or stale falls back to the first layout.
    public var activeLayoutID: UUID?

    public init(name: String, layouts: [PaneLayout] = [], activeLayoutID: UUID? = nil) {
        self.name = name
        self.layouts = layouts
        self.activeLayoutID = activeLayoutID
    }

    /// A newly connected display: the five-colour cascade, scaled to the display when used.
    public static func seeded(name: String) -> DisplayLayouts {
        let cascade = DefaultLayouts.cascade()
        return DisplayLayouts(name: name, layouts: [cascade], activeLayoutID: cascade.id)
    }

    public var activeLayout: PaneLayout? {
        if let activeLayoutID, let layout = layouts.first(where: { $0.id == activeLayoutID }) {
            return layout
        }
        return layouts.first
    }

    /// Replaces the layout with the same ID, or appends it as a new one.
    public mutating func upsert(_ layout: PaneLayout) {
        if let index = layouts.firstIndex(where: { $0.id == layout.id }) {
            layouts[index] = layout
        } else {
            layouts.append(layout)
        }
    }

    public mutating func removeLayout(id: UUID) {
        layouts.removeAll { $0.id == id }
        if activeLayoutID == id {
            activeLayoutID = nil
        }
    }
}

/// Everything DanDanPane saves to disk (schema v3: layouts per display).
public struct LayoutDocument: Codable, Hashable, Sendable {
    public static let currentVersion = 3

    public var version: Int
    /// Layouts per display identifier (CGDisplay UUID). Remembered across connections, so each
    /// monitor at home or at work keeps its own panes.
    public var displays: [String: DisplayLayouts]

    public init(displays: [String: DisplayLayouts] = [:]) {
        self.version = Self.currentVersion
        self.displays = displays
    }

    public func layouts(for displayKey: String) -> [PaneLayout] {
        displays[displayKey]?.layouts ?? []
    }

    public func activeLayout(for displayKey: String) -> PaneLayout? {
        displays[displayKey]?.activeLayout
    }

    /// Adds a display seen for the first time, seeded with the cascade. Returns whether it was added.
    @discardableResult
    public mutating func registerDisplay(_ displayKey: String, name: String) -> Bool {
        if displays[displayKey] != nil {
            if !name.isEmpty, displays[displayKey]?.name != name {
                displays[displayKey]?.name = name
            }
            return false
        }
        displays[displayKey] = .seeded(name: name)
        return true
    }

    public mutating func setActiveLayout(_ layoutID: UUID?, for displayKey: String) {
        displays[displayKey]?.activeLayoutID = layoutID
    }

    /// Saves an edited or new layout into one display's list. A new layout becomes active there.
    public mutating func upsertLayout(_ layout: PaneLayout, for displayKey: String) {
        var entry = displays[displayKey] ?? DisplayLayouts(name: "")
        let isNew = !entry.layouts.contains { $0.id == layout.id }
        entry.upsert(layout)
        if isNew {
            entry.activeLayoutID = layout.id
        }
        displays[displayKey] = entry
    }

    public mutating func removeLayout(id: UUID, for displayKey: String) {
        displays[displayKey]?.removeLayout(id: id)
    }
}

/// Schema v2 (shared layouts, active layout per display), kept only to migrate to v3.
struct LayoutDocumentV2: Decodable {
    var layouts: [PaneLayout]
    var activeLayoutIDs: [String: UUID]

    /// Every display recorded in v2 gets its own copy of the whole list, with fresh IDs so that
    /// layouts stay unique across displays, and keeps the layout it had applied.
    func migrated() -> LayoutDocument {
        var document = LayoutDocument()
        for (displayKey, activeID) in activeLayoutIDs.sorted(by: { $0.key < $1.key }) {
            var activeCopyID: UUID?
            let copies = layouts.map { layout in
                var copy = layout
                copy.id = UUID()
                if layout.id == activeID {
                    activeCopyID = copy.id
                }
                return copy
            }
            document.displays[displayKey] = DisplayLayouts(name: "", layouts: copies, activeLayoutID: activeCopyID)
        }
        return document
    }
}

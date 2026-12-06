import AppKit
import CoreGraphics
import PaneModel

/// Bridges `NSScreen` (AppKit coordinates) to pane space and Quartz coordinates.
///
/// Pane space is per display: points from the top-left of that display, menu bar included.
/// Operations target the display under the mouse cursor.
@MainActor
enum ScreenGeometry {
    /// The display whose AppKit origin is (0, 0); Quartz coordinates are measured from its top-left.
    static var primaryScreen: NSScreen? {
        NSScreen.screens.first
    }

    /// The display under the mouse cursor, or the primary display if none contains it.
    static var screenUnderCursor: NSScreen? {
        let location = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(location, $0.frame, false) } ?? primaryScreen
    }

    static var displayKeyUnderCursor: String {
        screenUnderCursor.map(displayKey(of:)) ?? DisplayKey.primary
    }

    static var primaryDisplayKey: String {
        primaryScreen.map(displayKey(of:)) ?? DisplayKey.primary
    }

    static var primaryHeight: CGFloat {
        primaryScreen?.frame.height ?? 0
    }

    /// The CoreGraphics display ID; cheap, but changes across reconnects. Use `displayKey(of:)` to save.
    static func displayID(of screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)
            .map { CGDirectDisplayID($0.uint32Value) }
    }

    /// Stable identifier for `screen`, falling back to `DisplayKey.primary`.
    static func displayKey(of screen: NSScreen) -> String {
        guard
            let displayID = displayID(of: screen),
            let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue(),
            let string = CFUUIDCreateString(nil, uuid) as String?
        else {
            return DisplayKey.primary
        }
        return string
    }

    /// The display's size in points.
    static func paneSize(of screen: NSScreen) -> PaneSize {
        PaneSize(width: screen.frame.width, height: screen.frame.height)
    }

    /// The display's frame in Quartz global coordinates (origin top-left of the primary display).
    static func quartzFrame(of screen: NSScreen) -> CGRect {
        CGRect(
            x: screen.frame.minX,
            y: primaryHeight - screen.frame.maxY,
            width: screen.frame.width,
            height: screen.frame.height
        )
    }

    /// Height of the menu bar at the top of `screen`, in points; 0 when it hides automatically.
    /// Windows cannot overlap it, so panes and snapped windows stay below it.
    static func menuBarHeight(of screen: NSScreen) -> Double {
        max(0, screen.frame.maxY - screen.visibleFrame.maxY)
    }

    /// The area not covered by the menu bar and Dock, in pane space of `screen`.
    static func visiblePaneBounds(of screen: NSScreen) -> PaneRect {
        let frame = screen.frame
        let visible = screen.visibleFrame
        return PaneRect(
            x: visible.minX - frame.minX,
            y: frame.maxY - visible.maxY,
            width: visible.width,
            height: visible.height
        )
    }

    /// The current mouse location in Quartz global coordinates.
    static var quartzMouseLocation: CGPoint {
        let location = NSEvent.mouseLocation
        return CGPoint(x: location.x, y: primaryHeight - location.y)
    }
}

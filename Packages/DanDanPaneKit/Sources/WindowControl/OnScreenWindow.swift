import CoreGraphics
import Foundation

/// A window the window server is showing right now, on the current Space of its display.
///
/// An app answers Accessibility hit tests from all of its windows, including those on other
/// Spaces (操作スペース), so the window it returns for a point can be one the user cannot see.
/// The window server's list holds only what is on screen, and is used to check that answer.
/// Frames are in Quartz global coordinates, as for `AXWindow`.
public struct OnScreenWindow: Equatable, Sendable {
    /// The window server's number for the window; other windows can be ordered relative to it.
    public var windowNumber: CGWindowID
    public var processID: pid_t
    public var frame: CGRect
    /// The window level; 0 for ordinary document windows.
    public var layer: Int
    public var alpha: Double

    public init(windowNumber: CGWindowID = 0, processID: pid_t, frame: CGRect, layer: Int = 0, alpha: Double = 1) {
        self.windowNumber = windowNumber
        self.processID = processID
        self.frame = frame
        self.layer = layer
        self.alpha = alpha
    }

    /// The windows on screen now, front to back. Empty if the window server could not be asked.
    /// Reading owner, bounds and level needs no Screen Recording permission.
    public static func current() -> [OnScreenWindow] {
        guard let info = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else { return [] }
        return parse(info)
    }

    static func parse(_ info: [[String: Any]]) -> [OnScreenWindow] {
        info.compactMap { entry in
            guard
                let pid = (entry[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                let bounds = entry[kCGWindowBounds as String] as? NSDictionary,
                let frame = CGRect(dictionaryRepresentation: bounds)
            else { return nil }
            let layer = (entry[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
            let alpha = (entry[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1
            let number = (entry[kCGWindowNumber as String] as? NSNumber)?.uint32Value ?? 0
            return OnScreenWindow(windowNumber: number, processID: pid, frame: frame, layer: layer, alpha: alpha)
        }
    }

    /// The front-most ordinary window under `point` in `windows` (front to back).
    /// Menus, the Dock, the menu bar and other raised or invisible windows are skipped.
    public static func frontmost(at point: CGPoint, in windows: [OnScreenWindow]) -> OnScreenWindow? {
        windows.first { $0.layer == 0 && $0.alpha > 0 && $0.frame.contains(point) }
    }

    /// Whether an Accessibility frame of `processID`'s window is this window.
    public func matches(processID: pid_t, frame other: CGRect) -> Bool {
        self.processID == processID
            && FrameChange.sameOrigin(frame, other)
            && FrameChange.sameSize(frame, other)
    }
}

import ApplicationServices
import CoreGraphics

/// A window of another app, reached through the Accessibility API.
///
/// Frames are in Quartz global coordinates (origin top-left of the primary display).
public struct AXWindow {
    public let element: AXUIElement

    public init(element: AXUIElement) {
        self.element = element
    }

    /// The focused window of the frontmost app.
    public static func focused() -> AXWindow? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.25)
        guard
            let app: AXUIElement = system.copyAttribute(kAXFocusedApplicationAttribute),
            let window: AXUIElement = app.copyAttribute(kAXFocusedWindowAttribute)
        else { return nil }
        return AXWindow(element: window)
    }

    /// The window under a point in Quartz global coordinates.
    public static func at(_ point: CGPoint) -> AXWindow? {
        let system = AXUIElementCreateSystemWide()
        // Called from mouse events on the main thread: do not hang on a busy app.
        AXUIElementSetMessagingTimeout(system, 0.25)
        var hit: AXUIElement?
        if AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success,
           let hit,
           let resolved = resolveWindow(from: hit) {
            return resolved
        }
        // Fallback: clicking titlebars or custom window chrome can miss hit-testing;
        // check the focused window if it contains the cursor.
        if let focused = Self.focused(),
           let frame = focused.frame,
           frame.contains(point) {
            return focused
        }
        return nil
    }

    /// Resolves an `AXWindow` from an arbitrary hit-tested element.
    ///
    /// Clicking a window's titlebar often returns the `AXWindow` itself (for which `kAXWindowAttribute`
    /// is unsupported), or a deeply nested chrome element whose window is found via `kAXParentAttribute`.
    private static func resolveWindow(from element: AXUIElement) -> AXWindow? {
        if element.role == kAXWindowRole as String {
            return AXWindow(element: element)
        }
        if let window: AXUIElement = element.copyAttribute(kAXWindowAttribute) {
            return AXWindow(element: window)
        }
        var current = element
        for _ in 0..<16 {
            guard let parent: AXUIElement = current.copyAttribute(kAXParentAttribute) else {
                break
            }
            if parent.role == kAXWindowRole as String {
                return AXWindow(element: parent)
            }
            current = parent
        }
        return nil
    }

    /// The process that owns the window.
    public var processID: pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(element, &pid) == .success ? pid : nil
    }

    public var frame: CGRect? {
        guard
            let positionValue: AXValue = element.copyAttribute(kAXPositionAttribute),
            let sizeValue: AXValue = element.copyAttribute(kAXSizeAttribute)
        else { return nil }
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(positionValue, .cgPoint, &origin),
              AXValueGetValue(sizeValue, .cgSize, &size)
        else { return nil }
        return CGRect(origin: origin, size: size)
    }

    /// Moves and resizes the window. Apps may clamp the size to their own limits.
    @discardableResult
    public func setFrame(_ frame: CGRect) -> Bool {
        var origin = frame.origin
        var size = frame.size
        guard let positionValue = AXValueCreate(.cgPoint, &origin),
              let sizeValue = AXValueCreate(.cgSize, &size)
        else { return false }

        AXUIElementSetMessagingTimeout(element, 0.5)

        // Chromium / Electron apps animate or reject AX geometry changes while
        // AXEnhancedUserInterface is enabled. Temporarily disable it during setFrame.
        let appElement = processID.map { AXUIElementCreateApplication($0) }
        let enhancedUIKey = "AXEnhancedUserInterface" as CFString
        let hadEnhancedUI = (appElement?.copyAttribute(enhancedUIKey as String) as Bool?) == true
        if hadEnhancedUI, let appElement {
            AXUIElementSetAttributeValue(appElement, enhancedUIKey, kCFBooleanFalse)
        }
        defer {
            if hadEnhancedUI, let appElement {
                AXUIElementSetAttributeValue(appElement, enhancedUIKey, kCFBooleanTrue)
            }
        }

        // Size, position, size: moving first can fail when the new size does not
        // fit at the old position, and some apps only accept the size after moving.
        let firstSize = AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, sizeValue)
        let position = AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, positionValue)
        let secondSize = AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, sizeValue)
        return position == .success && (firstSize == .success || secondSize == .success)
    }
}

extension AXUIElement {
    fileprivate var role: String? {
        copyAttribute(kAXRoleAttribute)
    }

    fileprivate func copyAttribute<T>(_ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, name as CFString, &value) == .success else {
            return nil
        }
        return value as? T
    }
}

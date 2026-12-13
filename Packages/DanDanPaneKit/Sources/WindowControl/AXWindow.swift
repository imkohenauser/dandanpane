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

    /// The window under a point in Quartz global coordinates, on the Space the user is looking at.
    ///
    /// An app answers the hit test from all of its windows, whichever Space (操作スペース) they are on,
    /// so on any Space but the one it was last used in it can return a hidden window at the same place.
    /// That window never moves while the visible one is dragged, and the drag would not snap. Every
    /// answer is therefore checked against the window server's on-screen list, and a hidden one is
    /// replaced by the visible window under the point.
    public static func at(_ point: CGPoint) -> AXWindow? {
        let system = AXUIElementCreateSystemWide()
        // Called from mouse events on the main thread: do not hang on a busy app.
        AXUIElementSetMessagingTimeout(system, 0.25)
        let onScreen = OnScreenWindow.current()

        var hit: AXUIElement?
        if AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success,
           let hit,
           let resolved = resolveWindow(from: hit),
           resolved.isShown(in: onScreen) {
            return resolved
        }
        // The visible window under the point, found among its app's windows by its frame.
        if let visible = OnScreenWindow.frontmost(at: point, in: onScreen),
           let window = window(of: visible) {
            return window
        }
        // Fallback: clicking titlebars or custom window chrome can miss hit-testing;
        // check the focused window if it contains the cursor.
        if let focused = Self.focused(),
           let frame = focused.frame,
           frame.contains(point),
           focused.isShown(in: onScreen) {
            return focused
        }
        return nil
    }

    /// Whether this window is one of `onScreen`. With no list to check against, it is taken as shown.
    private func isShown(in onScreen: [OnScreenWindow]) -> Bool {
        guard !onScreen.isEmpty else { return true }
        return self.onScreen(in: onScreen) != nil
    }

    /// This window as the window server lists it in `onScreen`, matched by owner and frame.
    public func onScreen(in onScreen: [OnScreenWindow]) -> OnScreenWindow? {
        guard let processID, let frame else { return nil }
        return onScreen.first { $0.matches(processID: processID, frame: frame) }
    }

    /// The Accessibility window of the app owning `visible` whose frame is that window's.
    private static func window(of visible: OnScreenWindow) -> AXWindow? {
        let app = AXUIElementCreateApplication(visible.processID)
        AXUIElementSetMessagingTimeout(app, 0.25)
        guard let windows: [AXUIElement] = app.copyAttribute(kAXWindowsAttribute) else { return nil }
        return windows
            .lazy
            .map(AXWindow.init(element:))
            .first { window in
                window.frame.map { visible.matches(processID: visible.processID, frame: $0) } ?? false
            }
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

    /// The result of `setFrame(_:on:)`.
    public struct FrameChangeResult: Sendable {
        /// The window's frame after the change, as the app reports it.
        public var frame: CGRect?
        /// Writes sent to the app, in order, corrections included.
        public var steps: [FrameChange.Step] = []
        /// Whether the planned writes left the frame off target and were repeated once.
        public var corrected = false

        /// Whether the window ended at the target. An app may hold it at its own minimum or fixed size.
        public func reached(_ target: CGRect) -> Bool {
            guard let frame else { return false }
            return FrameChange.sameOrigin(frame, target) && FrameChange.sameSize(frame, target)
        }
    }

    /// Moves and resizes the window to `target` on a display whose frame is `display`, both in Quartz
    /// global coordinates. Writes only what differs, in the order `FrameChange` gives, then repeats once
    /// whatever did not take. Apps may still clamp the size to their own limits.
    @discardableResult
    public func setFrame(_ target: CGRect, on display: CGRect) -> FrameChangeResult {
        AXUIElementSetMessagingTimeout(element, 0.5)
        guard let current = frame else { return FrameChangeResult() }
        let steps = FrameChange.steps(from: current, to: target, display: display)
        guard !steps.isEmpty else { return FrameChangeResult(frame: current) }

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

        var result = FrameChangeResult()
        for step in steps {
            write(step, of: target)
            result.steps.append(step)
        }
        result.frame = frame
        // An app that refused a write at the in-between frame (a size that did not fit there, or a move
        // the system pushed back) usually takes it at the final one. Repeat once, never more: an app
        // holding a minimum size would refuse again.
        if let actual = result.frame {
            let corrections = FrameChange.corrections(actual: actual, target: target)
            if !corrections.isEmpty {
                for step in corrections {
                    write(step, of: target)
                    result.steps.append(step)
                }
                result.corrected = true
                result.frame = frame
            }
        }
        return result
    }

    @discardableResult
    private func write(_ step: FrameChange.Step, of target: CGRect) -> AXError {
        switch step {
        case .position:
            var origin = target.origin
            guard let value = AXValueCreate(.cgPoint, &origin) else { return .failure }
            return AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value)
        case .size:
            var size = target.size
            guard let value = AXValueCreate(.cgSize, &size) else { return .failure }
            return AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, value)
        }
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

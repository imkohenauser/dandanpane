import AppKit
import OSLog
import PaneGeometry
import PaneModel
import WindowControl

/// Watches mouse events in every app and snaps a window into a pane when it is
/// dragged with ⇧ held and released over that pane.
///
/// Panes come from the layout applied to the display under the cursor. When the cursor moves to
/// another display mid-drag, the overlay and the hit test follow it.
@MainActor
final class DragSnapController {
    private let model: AppModel
    private let overlay: OverlayController
    private let isEditorVisible: () -> Bool
    private let logger = Logger(subsystem: "com.imkohenauser.dandanpane", category: "DragSnapController")
    /// The time each drop takes to place its window, for Instruments (os_signpost).
    private let signposter = OSSignposter(subsystem: "com.imkohenauser.dandanpane", category: "DragSnap")

    private var monitor: Any?
    private var screenObserver: (any NSObjectProtocol)?
    private var session = DragSnapSession()
    private var window: AXWindow?
    private var windowStartOrigin: CGPoint?
    /// The dragged window's number in the window server. The overlay is ordered just below it, so the
    /// window being dragged stays above the panes while every other window is below them.
    private var windowNumber: CGWindowID?
    private var isMouseButtonDown = false
    /// Window lookups still allowed during this drag when none was found at mouse-down.
    /// Each lookup is a synchronous Accessibility call into the app under the cursor (up to 0.25 s),
    /// so a drag that never lands on a window must not repeat it on every drag event.
    /// Retries are spaced out so they still cover an app that takes a moment to come to the front.
    private var remainingLazyLookups = 0
    private var nextLazyLookup: TimeInterval = 0
    private static let maxLazyLookups = 5
    private static let lazyLookupInterval: TimeInterval = 0.1
    /// `displayKey(of:)` asks CoreGraphics for a UUID; remember it per display ID.
    private var displayKeys: [CGDirectDisplayID: String] = [:]

    init(
        model: AppModel,
        overlay: OverlayController,
        isEditorVisible: @escaping () -> Bool = { false }
    ) {
        self.model = model
        self.overlay = overlay
        self.isEditorVisible = isEditorVisible
    }

    func start() {
        guard monitor == nil else { return }
        // Global monitors run on the main thread.
        monitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDown, .leftMouseDragged, .leftMouseUp, .flagsChanged]
        ) { [weak self] event in
            let type = event.type
            let isShift = event.modifierFlags.contains(.shift)
            MainActor.assumeIsolated {
                self?.handle(type, isShiftDown: isShift)
            }
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.displayKeys.removeAll()
                self.updateCursorDisplay()
            }
        }
        updateCursorDisplay()
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        screenObserver = nil
        reset()
    }

    private func handle(_ type: NSEvent.EventType, isShiftDown: Bool) {
        switch type {
        case .mouseMoved:
            updateCursorDisplay()
        case .leftMouseDown:
            updateCursorDisplay()
            mouseDown()
        case .leftMouseDragged:
            updateCursorDisplay()
            mouseMoved(isShiftDown: isShiftDown)
        case .flagsChanged:
            mouseMoved(isShiftDown: isShiftDown)
        case .leftMouseUp:
            mouseUp(isShiftDown: isShiftDown)
        default:
            break
        }
    }

    // MARK: Displays

    private func displayKey(of screen: NSScreen) -> String {
        guard let displayID = ScreenGeometry.displayID(of: screen) else {
            return ScreenGeometry.displayKey(of: screen)
        }
        if let key = displayKeys[displayID] {
            return key
        }
        let key = ScreenGeometry.displayKey(of: screen)
        displayKeys[displayID] = key
        return key
    }

    private func updateCursorDisplay() {
        guard let screen = ScreenGeometry.screenUnderCursor else { return }
        model.updateCursorDisplay(displayKey(of: screen))
    }

    /// The display under the cursor, its applied layout scaled to it, and the cursor in its pane space.
    private struct Target {
        let screen: NSScreen
        let displayKey: String
        let layout: PaneLayout?
        let panes: [Pane]
        let point: CGPoint
    }

    private func currentTarget() -> Target? {
        guard let screen = ScreenGeometry.screenUnderCursor else { return nil }
        let key = displayKey(of: screen)
        let layout = model.activeLayout(on: key)
        // Panes stay below the menu bar: macOS keeps windows out of it, so a pane reaching into it
        // would leave the snapped window shifted down. The overlay shows the same trimmed rects.
        let menuBar = ScreenGeometry.menuBarHeight(of: screen)
        let panes = (layout.map {
            PaneScaling.scaledPanes(for: $0, targetSize: ScreenGeometry.paneSize(of: screen))
        } ?? []).map { pane in
            var trimmed = pane
            trimmed.frame = Snapping.belowTopInset(pane.frame, inset: menuBar)
            return trimmed
        }
        let point = ScreenSpace.panePoint(
            ScreenGeometry.quartzMouseLocation,
            displayFrame: ScreenGeometry.quartzFrame(of: screen)
        )
        return Target(screen: screen, displayKey: key, layout: layout, panes: panes, point: point)
    }

    // MARK: Drag

    private func checkAccessibilityTrusted() -> Bool {
        let trusted = AccessibilityPermission.isTrusted
        if trusted != model.isAccessibilityTrusted {
            model.refreshAccessibility()
        }
        return trusted
    }

    private func acquireWindow(at point: CGPoint) -> (AXWindow, CGPoint)? {
        guard let window = AXWindow.at(point),
              window.processID != ProcessInfo.processInfo.processIdentifier,
              let frame = window.frame
        else { return nil }
        return (window, frame.origin)
    }

    private func mouseDown() {
        reset()
        guard checkAccessibilityTrusted(), !model.document.displays.isEmpty, !isEditorVisible() else { return }
        isMouseButtonDown = true
        remainingLazyLookups = Self.maxLazyLookups
        nextLazyLookup = 0
        if let (window, origin) = acquireWindow(at: ScreenGeometry.quartzMouseLocation) {
            self.window = window
            self.windowStartOrigin = origin
            session.begin()
        }
    }

    private func mouseMoved(isShiftDown: Bool) {
        guard isMouseButtonDown, !isEditorVisible() else { return }
        defer { lookUpWindowNumberIfNeeded() }

        // If the target app wasn't focused yet at mouseDown, acquire its window lazily on drag,
        // a few times at most per drag and no more often than every 0.1 s.
        if !session.isTracking {
            let now = ProcessInfo.processInfo.systemUptime
            guard remainingLazyLookups > 0, now >= nextLazyLookup else { return }
            remainingLazyLookups -= 1
            nextLazyLookup = now + Self.lazyLookupInterval
            if let (window, origin) = acquireWindow(at: ScreenGeometry.quartzMouseLocation) {
                self.window = window
                self.windowStartOrigin = origin
                session.begin()
            } else {
                return
            }
        }

        // Read the window's position only while ⇧ is down and until it is seen to move; one AX call
        // per event. The comparison is against the position at mouse-down, so a move made before ⇧
        // was pressed is still caught, and drags without ⇧ (text selection and so on) cost no AX calls.
        var moved = false
        if isShiftDown, !session.hasWindowMoved, let origin = window?.frame?.origin, let start = windowStartOrigin {
            moved = origin != start
        }
        guard let target = currentTarget() else { return }
        session.update(point: target.point, isShiftDown: isShiftDown, windowMoved: moved, panes: target.panes)
        syncOverlay(target)
    }

    private func mouseUp(isShiftDown: Bool) {
        let dropTarget = currentTarget()
        let pane: Pane? = if session.isTracking, let dropTarget {
            session.end(point: dropTarget.point, isShiftDown: isShiftDown, panes: dropTarget.panes)
        } else {
            nil
        }
        let window = self.window
        reset()
        if overlay.isVisible {
            overlay.hide()
        }
        guard let pane, let window, let dropTarget else { return }
        let display = ScreenGeometry.quartzFrame(of: dropTarget.screen)
        let frame = ScreenSpace.globalRect(for: pane.frame, displayFrame: display)
        place(window, at: frame, on: display)
    }

    /// Moves the dropped window into its pane right away.
    ///
    /// There is no wait for the drag to settle. The end of the drag reaches the app before these writes
    /// do, and in measured ⇧-drags over Finder, Safari, Chrome, TextEdit and VS Code, released at rest or
    /// still moving, no placed window was pulled back; a fixed wait only delayed every drop.
    /// The writes run here on the main thread, so the next drag is handled only after they are done.
    private func place(_ window: AXWindow, at frame: CGRect, on display: CGRect) {
        let interval = signposter.beginInterval("Place", id: signposter.makeSignpostID())
        let result = window.setFrame(frame, on: display)
        signposter.endInterval("Place", interval, "\(result.steps.count) writes")
        if !result.reached(frame) {
            // Usually an app holding its minimum size, or a window that cannot be resized.
            logger.notice("Window kept \(String(describing: result.frame), privacy: .public) for pane \(String(describing: frame), privacy: .public)")
        }
    }

    /// Finds the dragged window's number once it snaps. It is matched by owner and frame, which can
    /// disagree for a moment while the window moves, so a miss is tried again on the next event.
    private func lookUpWindowNumberIfNeeded() {
        guard session.isSnapping, windowNumber == nil, let window else { return }
        windowNumber = window.onScreen(in: OnScreenWindow.current())?.windowNumber
        if let windowNumber {
            syncOverlayOrder(below: windowNumber)
        }
    }

    private func syncOverlayOrder(below windowNumber: CGWindowID) {
        if overlay.isVisible {
            overlay.order(below: Int(windowNumber))
        }
    }

    private func syncOverlay(_ target: Target) {
        if session.isSnapping, let layout = target.layout {
            overlay.show(
                layout: layout,
                panes: target.panes,
                number: model.number(of: layout, on: target.displayKey),
                on: target.screen,
                below: windowNumber.map(Int.init)
            )
            overlay.highlight(session.hoveredPaneID)
        } else if overlay.isVisible {
            overlay.hide()
        }
    }

    private func reset() {
        isMouseButtonDown = false
        remainingLazyLookups = 0
        session.cancel()
        window = nil
        windowStartOrigin = nil
        windowNumber = nil
    }
}

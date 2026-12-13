import AppKit
import Observation
import PaneModel
import SwiftUI

/// State the ⇧-drag snap overlay view reads.
@MainActor
@Observable
final class OverlayState {
    /// The layout applied to the display the overlay is on.
    var layout: PaneLayout?
    /// Its panes as snapped on this display: scaled and kept below the menu bar.
    var panes: [Pane] = []
    /// The layout's position in the menu (⌃⌥n).
    var layoutNumber = 1
    var highlightedPaneID: Pane.ID?
    var displaySize: PaneSize = .viReference
}

/// Owns the click-through full-screen panel shown while ⇧-dragging a window to snap it into a pane.
/// The panel sits on one display at a time: the one under the cursor.
@MainActor
final class OverlayController {
    let state = OverlayState()
    private var panel: OverlayPanel?

    var isVisible: Bool {
        panel?.isVisible ?? false
    }

    /// Shows `layout` on `screen`, moving the panel there if it is on another display.
    ///
    /// With `windowNumber`, the panel sits among ordinary windows just below that window (the one being
    /// dragged), so it stays above the panes. Without it, the panel floats above every window.
    func show(layout: PaneLayout, panes: [Pane], number: Int, on screen: NSScreen, below windowNumber: Int? = nil) {
        if state.layout != layout {
            state.layout = layout
        }
        if state.panes != panes {
            state.panes = panes
        }
        if state.layoutNumber != number {
            state.layoutNumber = number
        }
        let size = ScreenGeometry.paneSize(of: screen)
        if state.displaySize != size {
            state.displaySize = size
        }

        let panel = panel ?? makePanel()
        if panel.frame != screen.frame {
            panel.setFrame(screen.frame, display: false)
        }
        if let windowNumber {
            order(below: windowNumber)
        } else {
            panel.level = OverlayPanel.floatingLevel
            if !panel.isVisible {
                panel.orderFrontRegardless()
            }
        }
    }

    /// Puts the panel among ordinary windows, just below window `windowNumber` of another app.
    /// Repeated on every drag event: the app may bring its window forward after the overlay appears.
    func order(below windowNumber: Int) {
        guard let panel else { return }
        if panel.level != .normal {
            panel.level = .normal
        }
        panel.order(.below, relativeTo: windowNumber)
    }

    func highlight(_ paneID: Pane.ID?) {
        if state.highlightedPaneID != paneID {
            state.highlightedPaneID = paneID
        }
    }

    func hide() {
        panel?.orderOut(nil)
        state.highlightedPaneID = nil
    }

    private func makePanel() -> OverlayPanel {
        let panel = OverlayPanel()
        panel.contentView = NSHostingView(
            rootView: OverlayView(state: state)
        )
        self.panel = panel
        return panel
    }
}

/// Borderless, click-through transparent panel above normal windows on every Space.
final class OverlayPanel: NSPanel {
    /// Above every window, the menu bar included; used until the dragged window is known.
    static let floatingLevel = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)

    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        level = Self.floatingLevel
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        animationBehavior = .none
    }
}

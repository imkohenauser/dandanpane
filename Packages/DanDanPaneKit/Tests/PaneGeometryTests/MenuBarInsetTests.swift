import Testing
import PaneModel
@testable import PaneGeometry

/// Panes stay below the menu bar.
@Suite struct MenuBarInsetTests {
    let screen = PaneSize(width: 1512, height: 982)
    let menuBar = 37.0

    @Test func paneReachingIntoMenuBarIsTrimmedKeepingBottom() {
        let rect = PaneRect(x: 0, y: 0, width: 756, height: 982)
        let trimmed = Snapping.belowTopInset(rect, inset: menuBar)
        #expect(trimmed == PaneRect(x: 0, y: 37, width: 756, height: 945))
    }

    @Test func paneBelowMenuBarIsUnchanged() {
        let rect = PaneRect(x: 144, y: 88, width: 960, height: 600)
        #expect(Snapping.belowTopInset(rect, inset: menuBar) == rect)
        #expect(Snapping.belowTopInset(PaneRect(x: 0, y: 0, width: 10, height: 10), inset: 0)
            == PaneRect(x: 0, y: 0, width: 10, height: 10))
    }

    @Test func movingCannotEnterMenuBar() {
        let moved = EditorSnapping.moved(
            PaneRect(x: 100, y: 100, width: 400, height: 300),
            deltaX: 0,
            deltaY: -200,
            grid: Grid(snapsToGrid: false, snapsToPanesAndEdges: false),
            otherPanes: [],
            screenSize: screen,
            topInset: menuBar
        )
        #expect(moved.y == menuBar)
    }

    @Test func movingSnapsToMenuBarBottom() {
        let moved = EditorSnapping.moved(
            PaneRect(x: 100, y: 100, width: 400, height: 300),
            deltaX: 0,
            deltaY: -58,
            grid: Grid(snapsToGrid: false, snapsToPanesAndEdges: true),
            otherPanes: [],
            screenSize: screen,
            topInset: menuBar
        )
        #expect(moved.y == menuBar)
    }

    @Test func resizingTopEdgeStopsAtMenuBar() {
        let resized = EditorSnapping.resized(
            PaneRect(x: 100, y: 100, width: 400, height: 300),
            handle: .top,
            deltaX: 0,
            deltaY: -500,
            grid: Grid(snapsToGrid: false, snapsToPanesAndEdges: false),
            otherPanes: [],
            screenSize: screen,
            topInset: menuBar
        )
        #expect(resized.y == menuBar)
        #expect(resized.maxY == 400)
    }

    @Test func editingTrimsExistingPanesAndClampsEdits() {
        var layout = PaneLayout(name: "左右", referenceSize: screen)
        layout.addPane(frame: PaneRect(x: 0, y: 0, width: 756, height: 982))
        var session = PaneEditorSession.editing(layout: layout, displaySize: screen, topInset: menuBar)
        let pane = session.workingLayout.panes[0]
        #expect(pane.frame == PaneRect(x: 0, y: 37, width: 756, height: 945))
        #expect(!session.hasUnsavedChanges)

        session.updatePaneFrame(id: pane.id, frame: PaneRect(x: 0, y: 0, width: 756, height: 500))
        #expect(session.workingLayout.panes[0].frame.y == menuBar)
    }
}

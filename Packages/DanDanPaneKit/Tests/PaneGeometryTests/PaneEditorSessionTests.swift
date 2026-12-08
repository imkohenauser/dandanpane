import CoreGraphics
import Foundation
import Testing
import PaneModel
@testable import PaneGeometry

@Suite struct EditorSnappingTests {
    let screen = PaneSize(width: 1512, height: 982)
    let defaultGrid = Grid(size: 20, snapsToGrid: true, snapsToPanesAndEdges: true)

    @Test func moveSnapsToOtherPaneEdgeBeforeGrid() {
        let other = Pane(name: "左", color: .blue, frame: PaneRect(x: 0, y: 24, width: 896, height: 958))
        let moving = PaneRect(x: 910, y: 24, width: 400, height: 300)
        // Moving left by 10 -> rawX = 900, within 8 pt of 896 (not a multiple of 20).
        let snapped = EditorSnapping.moved(
            moving,
            deltaX: -10,
            deltaY: 0,
            grid: defaultGrid,
            otherPanes: [other],
            screenSize: screen
        )
        #expect(snapped.x == 896)
        #expect(snapped.y == 24)
    }

    @Test func moveSnapsToGridWhenFarFromOtherEdges() {
        let moving = PaneRect(x: 100, y: 100, width: 300, height: 200)
        let snapped = EditorSnapping.moved(
            moving,
            deltaX: 27,
            deltaY: 13,
            grid: defaultGrid,
            otherPanes: [],
            screenSize: screen
        )
        #expect(snapped.x == 120)
        #expect(snapped.y == 120)
    }

    @Test func moveClampsInsideScreen() {
        let moving = PaneRect(x: 100, y: 100, width: 400, height: 300)
        let topLeft = EditorSnapping.moved(
            moving,
            deltaX: -500,
            deltaY: -500,
            grid: Grid(size: 20, snapsToGrid: false, snapsToPanesAndEdges: false),
            otherPanes: [],
            screenSize: screen
        )
        #expect(topLeft.x == 0)
        #expect(topLeft.y == 0)

        let bottomRight = EditorSnapping.moved(
            moving,
            deltaX: 2000,
            deltaY: 2000,
            grid: Grid(size: 20, snapsToGrid: false, snapsToPanesAndEdges: false),
            otherPanes: [],
            screenSize: screen
        )
        #expect(bottomRight.maxX == screen.width)
        #expect(bottomRight.maxY == screen.height)
    }

    @Test func resizeFromTopLeftEnforcesMinimumWithoutMovingOppositeCorner() {
        let initial = PaneRect(x: 200, y: 200, width: 200, height: 200)
        let resized = EditorSnapping.resized(
            initial,
            handle: .topLeft,
            deltaX: 500,
            deltaY: 500,
            grid: Grid(size: 20, snapsToGrid: false, snapsToPanesAndEdges: false),
            otherPanes: [],
            screenSize: screen
        )
        #expect(resized.maxX == initial.maxX)
        #expect(resized.maxY == initial.maxY)
        #expect(resized.width == EditorSnapping.minimumSize.width)
        #expect(resized.height == EditorSnapping.minimumSize.height)
    }

    @Test func resizeFromRightSnapsToOtherPaneEdge() {
        let other = Pane(name: "右", color: .yellow, frame: PaneRect(x: 896, y: 24, width: 616, height: 480))
        let initial = PaneRect(x: 0, y: 24, width: 800, height: 480)
        let resized = EditorSnapping.resized(
            initial,
            handle: .right,
            deltaX: 93,
            deltaY: 0,
            grid: defaultGrid,
            otherPanes: [other],
            screenSize: screen
        )
        #expect(resized.x == 0)
        #expect(resized.maxX == 896)
    }

    @Test func drawnHandlesReversedDragDirection() {
        let rect = EditorSnapping.drawn(
            from: CGPoint(x: 500, y: 400),
            to: CGPoint(x: 203, y: 102),
            grid: defaultGrid,
            otherPanes: [],
            screenSize: screen
        )
        #expect(rect == PaneRect(x: 200, y: 100, width: 300, height: 300))
    }
}

@Suite struct PaneEditorSessionTests {
    let screen = PaneSize(width: 1512, height: 982)
    let visibleBounds = PaneRect(x: 0, y: 24, width: 1512, height: 958)

    @Test func editingExistingLayoutStartsClean() {
        let cascade = DefaultLayouts.cascade()
        let session = PaneEditorSession.editing(layout: cascade, displaySize: screen)
        #expect(!session.isNewLayout)
        #expect(!session.isScaled)
        #expect(!session.hasUnsavedChanges)
        #expect(session.selectedPaneID == cascade.panes.last?.id)
    }

    @Test func editingScaledLayoutMarksIsScaledAndScalesWorkingPanes() {
        let cascade = DefaultLayouts.cascade()
        let target = PaneSize(width: 1280, height: 800)
        let session = PaneEditorSession.editing(layout: cascade, displaySize: target)
        #expect(session.isScaled)
        #expect(!session.hasUnsavedChanges)
        #expect(session.workingLayout.referenceSize == target)
        #expect(session.workingLayout.panes[0].frame != cascade.panes[0].frame)
    }

    @Test func addingPaneStartsDirtyAndSelectsNewPane() {
        let cascade = DefaultLayouts.cascade()
        let session = PaneEditorSession.addingPane(
            to: cascade,
            visibleBounds: visibleBounds,
            displaySize: screen
        )
        #expect(session.hasUnsavedChanges)
        #expect(session.workingLayout.panes.count == cascade.panes.count + 1)
        #expect(session.selectedPaneID == session.workingLayout.panes.last?.id)
        #expect(session.selectedPane?.color == .blue)
    }

    @Test func creatingNewLayoutStartsEmptyAndCleanUntilEdited() {
        var session = PaneEditorSession.creatingNew(displaySize: screen)
        #expect(session.isNewLayout)
        #expect(session.workingLayout.name == "名称未設定")
        #expect(session.workingLayout.panes.isEmpty)
        #expect(!session.hasUnsavedChanges)

        session.addPane(frame: PaneRect(x: 100, y: 100, width: 400, height: 300))
        #expect(session.hasUnsavedChanges)
        #expect(session.workingLayout.panes.count == 1)
    }

    @Test func colourChangeRenamesDefaultNameOnly() {
        var session = PaneEditorSession.creatingNew(displaySize: screen)
        session.addPane(frame: PaneRect(x: 100, y: 100, width: 300, height: 200))
        #expect(session.selectedPane?.name == "青")

        session.updateSelectedPaneColor(.yellow)
        #expect(session.selectedPane?.name == "黄")
        #expect(session.selectedPane?.color == .yellow)

        session.updateSelectedPaneName("メモ")
        session.updateSelectedPaneColor(.red)
        #expect(session.selectedPane?.name == "メモ")
        #expect(session.selectedPane?.color == .red)
    }

    @Test func reorderMovesPaneInStackingOrderAndSelectsIt() {
        var session = PaneEditorSession.creatingNew(displaySize: screen)
        for index in 0..<4 {
            session.addPane(frame: PaneRect(x: 100 + Double(index) * 40, y: 100, width: 300, height: 200))
        }
        let ids = session.workingLayout.panes.map(\.id)

        // Bring the backmost pane to the front.
        session.reorderPane(id: ids[0], to: 3)
        #expect(session.workingLayout.panes.map(\.id) == [ids[1], ids[2], ids[3], ids[0]])
        #expect(session.selectedPaneID == ids[0])

        // Send it one step back.
        session.reorderPane(id: ids[0], to: 2)
        #expect(session.workingLayout.panes.map(\.id) == [ids[1], ids[2], ids[0], ids[3]])

        // Out-of-range destinations clamp to the ends.
        session.reorderPane(id: ids[3], to: -5)
        #expect(session.workingLayout.panes.map(\.id) == [ids[3], ids[1], ids[2], ids[0]])
        session.reorderPane(id: ids[3], to: 99)
        #expect(session.workingLayout.panes.map(\.id) == [ids[1], ids[2], ids[0], ids[3]])
    }

    @Test func reorderIgnoresUnknownPane() {
        var session = PaneEditorSession.creatingNew(displaySize: screen)
        session.addPane(frame: PaneRect(x: 100, y: 100, width: 300, height: 200))
        session.addPane(frame: PaneRect(x: 140, y: 100, width: 300, height: 200))
        let before = session.workingLayout.panes
        let selected = session.selectedPaneID

        session.reorderPane(id: UUID(), to: 0)
        #expect(session.workingLayout.panes == before)
        #expect(session.selectedPaneID == selected)
    }

    /// Every colour, blue included, survives duplication whatever the pane count.
    @Test(arguments: PaneColor.allCases, 1...6)
    func duplicateKeepsColour(color: PaneColor, paneCount: Int) {
        var session = PaneEditorSession.creatingNew(displaySize: screen)
        for index in 0..<paneCount {
            session.addPane(frame: PaneRect(x: 100 + Double(index) * 40, y: 100, width: 300, height: 200))
        }
        session.updateSelectedPaneColor(color)
        #expect(session.duplicateSelectedPane()?.color == color)
    }

    @Test func duplicateDeleteNudgeAndCommit() {
        var session = PaneEditorSession.creatingNew(displaySize: screen)
        let first = session.addPane(frame: PaneRect(x: 100, y: 100, width: 400, height: 300))
        session.updateSelectedPaneName("メインエディタ")
        session.updateSelectedPaneColor(.red)

        let duplicate = session.duplicateSelectedPane()
        #expect(duplicate != nil)
        #expect(session.workingLayout.panes.count == 2)
        #expect(session.selectedPaneID == duplicate?.id)
        #expect(session.selectedPane?.frame == PaneRect(x: 120, y: 120, width: 400, height: 300))
        #expect(duplicate?.color == .red)
        #expect(duplicate?.name == "メインエディタ")

        session.nudgeSelectedPane(dx: -5, dy: 10)
        #expect(session.selectedPane?.frame == PaneRect(x: 115, y: 130, width: 400, height: 300))

        session.deleteSelectedPane()
        #expect(session.workingLayout.panes.count == 1)
        #expect(session.selectedPaneID == first.id)

        let committed = session.commit()
        #expect(committed.referenceSize == screen)
        #expect(committed.panes.count == 1)
        #expect(committed.panes[0].name == "メインエディタ")
        #expect(committed.panes[0].color == .red)
    }

    @Test func updatingLayoutNameMarksDirtyAndTrimsOnCommit() {
        let cascade = DefaultLayouts.cascade()
        var session = PaneEditorSession.editing(layout: cascade, displaySize: screen)
        #expect(!session.hasUnsavedChanges)

        session.updateLayoutName("  執筆  ")
        #expect(session.hasUnsavedChanges)
        #expect(session.commit().name == "執筆")

        session.updateLayoutName("   ")
        #expect(session.commit().name == "名称未設定")
    }
}

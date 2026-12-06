import CoreGraphics
import Testing
import PaneModel
@testable import PaneGeometry

@Suite struct DragSnapSessionTests {
    let left = Pane(name: "青", color: .blue, frame: PaneRect(x: 0, y: 0, width: 500, height: 800))
    let right = Pane(name: "黄", color: .yellow, frame: PaneRect(x: 500, y: 0, width: 500, height: 800))
    var panes: [Pane] { [left, right] }

    @Test func snapsWhenWindowMovedWithShift() {
        var session = DragSnapSession()
        session.begin()
        session.update(point: CGPoint(x: 100, y: 100), isShiftDown: true, windowMoved: true, panes: panes)
        #expect(session.isSnapping)
        #expect(session.hoveredPaneID == left.id)

        let target = session.end(point: CGPoint(x: 700, y: 100), isShiftDown: true, panes: panes)
        #expect(target?.id == right.id)
        #expect(!session.isTracking)
    }

    @Test func noSnapWithoutShift() {
        var session = DragSnapSession()
        session.begin()
        session.update(point: CGPoint(x: 100, y: 100), isShiftDown: false, windowMoved: true, panes: panes)
        #expect(!session.isSnapping)
        #expect(session.end(point: CGPoint(x: 100, y: 100), isShiftDown: false, panes: panes) == nil)
    }

    @Test func noSnapWhenWindowNeverMoved() {
        // Shift-dragging to select text inside a window must not snap it.
        var session = DragSnapSession()
        session.begin()
        session.update(point: CGPoint(x: 100, y: 100), isShiftDown: true, windowMoved: false, panes: panes)
        #expect(!session.isSnapping)
        #expect(session.end(point: CGPoint(x: 100, y: 100), isShiftDown: true, panes: panes) == nil)
    }

    @Test func shiftCanBePressedLateAndReleasedToCancel() {
        var session = DragSnapSession()
        session.begin()
        session.update(point: CGPoint(x: 100, y: 100), isShiftDown: false, windowMoved: true, panes: panes)
        session.update(point: CGPoint(x: 100, y: 100), isShiftDown: true, windowMoved: false, panes: panes)
        #expect(session.isSnapping)
        #expect(session.end(point: CGPoint(x: 100, y: 100), isShiftDown: false, panes: panes) == nil)
    }

    @Test func releasingOutsideAnyPaneDoesNotSnap() {
        var session = DragSnapSession()
        session.begin()
        session.update(point: CGPoint(x: 100, y: 100), isShiftDown: true, windowMoved: true, panes: panes)
        #expect(session.end(point: CGPoint(x: 1200, y: 100), isShiftDown: true, panes: panes) == nil)
    }

    @Test func updatesAreIgnoredWhenNotTracking() {
        var session = DragSnapSession()
        session.update(point: CGPoint(x: 100, y: 100), isShiftDown: true, windowMoved: true, panes: panes)
        #expect(!session.isSnapping)
    }
}

@Suite struct PaneTemplatesTests {
    let bounds = PaneRect(x: 0, y: 24, width: 1512, height: 958)

    @Test func halvesMeetOnAGridLine() {
        let halves = PaneTemplates.halves(in: bounds, step: 20)
        #expect(halves.count == 2)
        #expect(halves[0].maxX == halves[1].x)
        #expect(halves[0].maxX.truncatingRemainder(dividingBy: 20) == 0)
        #expect(halves[0].x == bounds.x)
        #expect(halves[1].maxX == bounds.maxX)
    }

    @Test func cascadeStepsAndWraps() {
        let first = PaneTemplates.cascade(index: 0, in: bounds, step: 20)
        let second = PaneTemplates.cascade(index: 1, in: bounds, step: 20)
        #expect(second.x - first.x == 40)
        #expect(second.y - first.y == 40)
        #expect(first.width == 760)

        for index in 0..<50 {
            let frame = PaneTemplates.cascade(index: index, in: bounds, step: 20)
            #expect(frame.maxX <= bounds.maxX + 20)
            #expect(frame.maxY <= bounds.maxY + 20)
        }
    }
}

import CoreGraphics
import Testing
@testable import WindowControl

@Suite struct FrameChangeTests {
    /// A 1512 × 982 display with its menu bar, as on a 14" MacBook Pro.
    let display = CGRect(x: 0, y: 0, width: 1512, height: 982)
    let leftHalf = CGRect(x: 0, y: 33, width: 756, height: 949)
    let rightHalf = CGRect(x: 756, y: 33, width: 756, height: 949)
    let bottomRightQuarter = CGRect(x: 756, y: 507, width: 756, height: 475)

    @Test func nothingToWriteWhenAlreadyThere() {
        #expect(FrameChange.steps(from: leftHalf, to: leftHalf, display: display) == [])
    }

    @Test func fractionalDifferencesDoNotCount() {
        // Scaled panes can land on fractions while apps report whole points.
        let target = leftHalf.insetBy(dx: 0.3, dy: 0.3)
        #expect(FrameChange.steps(from: leftHalf, to: target, display: display) == [])
    }

    @Test func sameSizeOnlyMoves() {
        #expect(FrameChange.steps(from: leftHalf, to: rightHalf, display: display) == [.position])
    }

    @Test func sameOriginOnlyResizes() {
        let wider = CGRect(origin: leftHalf.origin, size: CGSize(width: 1000, height: 949))
        #expect(FrameChange.steps(from: leftHalf, to: wider, display: display) == [.size])
    }

    @Test func resizesInPlaceFirstWhenTheNewSizeFitsThere() {
        // Dropped high on the left: the pane's size fits where the window is, so the app redraws there
        // and the move comes last.
        let dropped = CGRect(x: 60, y: 120, width: 500, height: 400)
        let topRightQuarter = CGRect(x: 756, y: 33, width: 756, height: 475)
        #expect(FrameChange.steps(from: dropped, to: topRightQuarter, display: display) == [.size, .position])
    }

    @Test func shrinkingInPlaceFirst() {
        // A smaller size always fits where a window that fits already is.
        let dropped = CGRect(x: 300, y: 200, width: 756, height: 700)
        let topLeftQuarter = CGRect(x: 0, y: 33, width: 756, height: 475)
        #expect(FrameChange.steps(from: dropped, to: topLeftQuarter, display: display) == [.size, .position])
    }

    @Test func movesFirstWhenTheNewSizeWouldReachPastTheEdge() {
        // Dropped low and to the right: resizing there would be cut at the display's edge.
        let dropped = CGRect(x: 800, y: 524, width: 500, height: 400)
        #expect(FrameChange.steps(from: dropped, to: leftHalf, display: display) == [.position, .size])
    }

    @Test func movesFirstWhenTheWindowAlreadyHangsOff() {
        // Dragged by the title bar, a tall window hangs off the bottom; even a smaller size would.
        let dropped = CGRect(x: 900, y: 500, width: 756, height: 949)
        #expect(FrameChange.steps(from: dropped, to: bottomRightQuarter, display: display) == [.position, .size])
    }

    @Test func movesFirstOntoAnotherDisplay() {
        // A window sized for a 27" display, dropped into a pane on the laptop display to its right
        // while still mostly on the 27": in place, the new size is not on the target display.
        let laptop = CGRect(x: 2560, y: 0, width: 1512, height: 982)
        let dropped = CGRect(x: 2300, y: 100, width: 2000, height: 1300)
        let pane = CGRect(x: 2560, y: 33, width: 756, height: 949)
        #expect(FrameChange.steps(from: dropped, to: pane, display: laptop) == [.position, .size])
    }

    @Test func displaysLeftOfOrAbovePrimaryWork() {
        // Negative global coordinates: a display to the left of and above the primary one.
        let external = CGRect(x: -1920, y: -200, width: 1920, height: 1080)
        let pane = CGRect(x: -1920, y: -175, width: 960, height: 1055)
        let dropped = CGRect(x: -1500, y: 0, width: 500, height: 400)
        #expect(FrameChange.steps(from: dropped, to: pane, display: external) == [.position, .size])
        let topRight = CGRect(x: -960, y: -175, width: 960, height: 500)
        #expect(FrameChange.steps(from: dropped, to: topRight, display: external) == [.size, .position])
    }

    @Test func correctionsRepeatOnlyWhatIsOff() {
        let target = rightHalf
        #expect(FrameChange.corrections(actual: target, target: target) == [])
        let pushedBack = CGRect(origin: CGPoint(x: 700, y: 33), size: target.size)
        #expect(FrameChange.corrections(actual: pushedBack, target: target) == [.position])
        let clamped = CGRect(origin: target.origin, size: CGSize(width: 800, height: 949))
        #expect(FrameChange.corrections(actual: clamped, target: target) == [.size])
        let both = CGRect(x: 10, y: 50, width: 300, height: 200)
        #expect(FrameChange.corrections(actual: both, target: target) == [.position, .size])
    }
}

import CoreGraphics
import Foundation
import Testing
@testable import WindowControl

@Suite struct OnScreenWindowTests {
    let menuBar = OnScreenWindow(processID: 10, frame: CGRect(x: 0, y: 0, width: 1512, height: 33), layer: 24)
    let front = OnScreenWindow(processID: 20, frame: CGRect(x: 100, y: 100, width: 600, height: 400))
    let behind = OnScreenWindow(processID: 30, frame: CGRect(x: 0, y: 33, width: 1512, height: 949))

    @Test func frontmostIsTheFirstOrdinaryWindowUnderThePoint() {
        let windows = [menuBar, front, behind]
        #expect(OnScreenWindow.frontmost(at: CGPoint(x: 200, y: 200), in: windows) == front)
        #expect(OnScreenWindow.frontmost(at: CGPoint(x: 900, y: 600), in: windows) == behind)
    }

    @Test func raisedAndInvisibleWindowsAreSkipped() {
        let clear = OnScreenWindow(processID: 40, frame: behind.frame, alpha: 0)
        #expect(OnScreenWindow.frontmost(at: CGPoint(x: 10, y: 10), in: [menuBar, behind]) == nil)
        #expect(OnScreenWindow.frontmost(at: CGPoint(x: 900, y: 600), in: [clear, behind]) == behind)
    }

    @Test func aWindowOnAnotherSpaceDoesNotMatch() {
        // The same app has a window at this place on another Space, slightly off from the visible one.
        let hidden = CGRect(x: 120, y: 100, width: 600, height: 400)
        #expect(front.matches(processID: 20, frame: front.frame))
        #expect(!front.matches(processID: 20, frame: hidden))
        #expect(!front.matches(processID: 99, frame: front.frame))
    }

    @Test func fractionalFramesStillMatch() {
        #expect(front.matches(processID: 20, frame: front.frame.insetBy(dx: 0.3, dy: 0.3)))
    }

    @Test func parsesTheWindowServerList() {
        let info: [[String: Any]] = [
            [
                kCGWindowNumber as String: NSNumber(value: 7),
                kCGWindowOwnerPID as String: NSNumber(value: 20),
                kCGWindowBounds as String: CGRect(x: 100, y: 100, width: 600, height: 400).dictionaryRepresentation,
                kCGWindowLayer as String: NSNumber(value: 0),
                kCGWindowAlpha as String: NSNumber(value: 1.0),
            ],
            // No bounds: skipped.
            [kCGWindowOwnerPID as String: NSNumber(value: 30)],
        ]
        var numbered = front
        numbered.windowNumber = 7
        #expect(OnScreenWindow.parse(info) == [numbered])
    }
}

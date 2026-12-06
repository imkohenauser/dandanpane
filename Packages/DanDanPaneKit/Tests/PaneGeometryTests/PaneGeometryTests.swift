import CoreGraphics
import Testing
import PaneModel
@testable import PaneGeometry

@Suite struct ScreenSpaceTests {
    @Test func flipIsItsOwnInverse() {
        let rect = CGRect(x: 10, y: 20, width: 300, height: 200)
        let flipped = ScreenSpace.flip(rect, primaryDisplayHeight: 982)
        #expect(flipped == CGRect(x: 10, y: 762, width: 300, height: 200))
        #expect(ScreenSpace.flip(flipped, primaryDisplayHeight: 982) == rect)
    }

    @Test func paneRectOnSecondaryDisplay() {
        let display = CGRect(x: 1512, y: -100, width: 1920, height: 1080)
        let pane = PaneRect(x: 160, y: 160, width: 480, height: 320)
        let global = ScreenSpace.globalRect(for: pane, displayFrame: display)
        #expect(global == CGRect(x: 1672, y: 60, width: 480, height: 320))
        #expect(ScreenSpace.panePoint(global.origin, displayFrame: display) == CGPoint(x: 160, y: 160))
    }
}

@Suite struct SnappingTests {
    @Test func valueSnapsToNearestGridLine() {
        #expect(Snapping.toGrid(29, step: 20) == 20)
        #expect(Snapping.toGrid(31, step: 20) == 40)
        #expect(Snapping.toGrid(31, step: 0) == 31)
    }

    @Test func rectSnapsAndKeepsMinimumSize() {
        let snapped = Snapping.toGrid(PaneRect(x: 12, y: 9, width: 4, height: 2), step: 20)
        #expect(snapped == PaneRect(x: 20, y: 0, width: 20, height: 20))
    }

    @Test func nearestCandidateWithinThreshold() {
        #expect(Snapping.toNearest(103, candidates: [0, 100, 200], threshold: 8) == 100)
        #expect(Snapping.toNearest(150, candidates: [0, 100, 200], threshold: 8) == 150)
    }

    @Test func topmostPaneWins() {
        let back = Pane(name: "1", color: .blue, frame: PaneRect(x: 0, y: 0, width: 200, height: 200))
        let front = Pane(name: "2", color: .yellow, frame: PaneRect(x: 100, y: 100, width: 200, height: 200))
        #expect(Snapping.pane(at: CGPoint(x: 150, y: 150), in: [back, front])?.id == front.id)
        #expect(Snapping.pane(at: CGPoint(x: 50, y: 50), in: [back, front])?.id == back.id)
        #expect(Snapping.pane(at: CGPoint(x: 400, y: 400), in: [back, front]) == nil)
    }
}

@Suite struct UnitsTests {
    @Test func pointsAndPixels() {
        #expect(Units.pixels(fromPoints: 160, scale: 2) == 320)
        #expect(Units.points(fromPixels: 320, scale: 2) == 160)
    }
}

@Suite struct PaneScalingTests {
    @Test func needsScalingDetectsDisplaySizeChanges() {
        let ref = PaneSize(width: 1512, height: 982)
        #expect(!PaneScaling.needsScaling(from: ref, to: PaneSize(width: 1512, height: 982)))
        #expect(PaneScaling.needsScaling(from: ref, to: PaneSize(width: 1920, height: 1080)))
        #expect(!PaneScaling.needsScaling(from: ref, to: PaneSize(width: 0, height: 1080)))
    }

    @Test func scalingIsExactIdentityForSameSize() {
        let rect = PaneRect(x: 144, y: 88, width: 960, height: 600)
        let scaled = PaneScaling.scale(rect, from: .viReference, to: .viReference)
        #expect(scaled == rect)
    }

    @Test func adjacentPanesStayFlushUnderFractionalScaling() {
        // Three-pane layout on 1512×982 scaled to 1728×1117, 1440×900, and 2560×1440.
        let left = PaneRect(x: 0, y: 24, width: 896, height: 958)
        let topRight = PaneRect(x: 896, y: 24, width: 616, height: 480)
        let bottomRight = PaneRect(x: 896, y: 504, width: 616, height: 478)

        for target in [PaneSize(width: 1728, height: 1117), PaneSize(width: 1440, height: 900), PaneSize(width: 2560, height: 1440)] {
            let sLeft = PaneScaling.scale(left, from: .viReference, to: target)
            let sTopRight = PaneScaling.scale(topRight, from: .viReference, to: target)
            let sBottomRight = PaneScaling.scale(bottomRight, from: .viReference, to: target)

            #expect(sLeft.maxX == sTopRight.x)
            #expect(sLeft.maxX == sBottomRight.x)
            #expect(sTopRight.maxY == sBottomRight.y)
            #expect(sTopRight.maxX == target.width)
            #expect(sBottomRight.maxY == target.height)
            // Every coordinate must be an integer point.
            for rect in [sLeft, sTopRight, sBottomRight] {
                #expect(rect.x == rect.x.rounded())
                #expect(rect.y == rect.y.rounded())
                #expect(rect.width == rect.width.rounded())
                #expect(rect.height == rect.height.rounded())
            }
        }
    }

    @Test func scaledPanesPreservesIdentityAndBounds() {
        let cascade = DefaultLayouts.cascade()
        let target = PaneSize(width: 1280, height: 800)
        let scaled = PaneScaling.scaledPanes(for: cascade, targetSize: target)

        #expect(scaled.count == cascade.panes.count)
        for (original, resized) in zip(cascade.panes, scaled) {
            #expect(resized.id == original.id)
            #expect(resized.name == original.name)
            #expect(resized.color == original.color)
            #expect(resized.frame.maxX <= target.width)
            #expect(resized.frame.maxY <= target.height)
        }
    }

    @Test func scalingKeepsMinimumOnePointSize() {
        let tiny = PaneRect(x: 10, y: 10, width: 2, height: 2)
        let scaled = PaneScaling.scale(tiny, from: PaneSize(width: 2000, height: 2000), to: PaneSize(width: 100, height: 100))
        #expect(scaled.width >= 1)
        #expect(scaled.height >= 1)
    }
}

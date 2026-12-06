import Foundation
import Testing
@testable import PaneModel

@Suite struct PaneColorTests {
    @Test func coloursFollowTheDefaultOrder() {
        #expect(PaneColor.allCases == [.blue, .yellow, .red, .white, .black])
        #expect(PaneColor.blue.hex == 0x1E3466)
        #expect(PaneColor.red.hex == 0xC7372F)
    }

    @Test func sixthPaneStartsAgainFromBlue() {
        #expect(PaneColor.forIndex(0) == .blue)
        #expect(PaneColor.forIndex(4) == .black)
        #expect(PaneColor.forIndex(5) == .blue)
        #expect(PaneColor.forIndex(6) == .yellow)
    }
}

@Suite struct LayoutTests {
    @Test func addPaneAssignsNameAndColourInOrder() {
        var layout = PaneLayout(name: "執筆")
        let first = layout.addPane(frame: PaneRect(x: 0, y: 0, width: 100, height: 100))
        let second = layout.addPane(frame: PaneRect(x: 100, y: 0, width: 100, height: 100), name: "ブラウザ")
        #expect(first.name == "青")
        #expect(first.color == .blue)
        #expect(second.name == "ブラウザ")
        #expect(second.color == .yellow)
    }

    @Test func rectContainsIsHalfOpen() {
        let rect = PaneRect(x: 10, y: 10, width: 10, height: 10)
        #expect(rect.contains(x: 10, y: 10))
        #expect(!rect.contains(x: 20, y: 15))
    }

    @Test func paneRoundsCoordinatesToIntegerPoints() {
        let pane = Pane(
            name: "メモ",
            color: .white,
            frame: PaneRect(x: 10.4, y: 20.6, width: 100.4, height: 50.2)
        )
        #expect(pane.frame == PaneRect(x: 10, y: 21, width: 101, height: 50))
    }

    @Test func defaultCascadeMatchesVISpec() {
        let cascade = DefaultLayouts.cascade()
        #expect(cascade.name == "カスケード")
        #expect(cascade.referenceSize == PaneSize(width: 1512, height: 982))
        #expect(cascade.panes.count == 5)
        #expect(cascade.panes.map(\.color) == [.blue, .yellow, .red, .white, .black])
        #expect(cascade.panes.map(\.name) == ["青", "黄", "赤", "白", "黒"])
        #expect(cascade.panes[0].frame == PaneRect(x: 144, y: 88, width: 960, height: 600))
        #expect(cascade.panes[4].frame == PaneRect(x: 400, y: 312, width: 960, height: 600))
        for index in 1..<cascade.panes.count {
            #expect(cascade.panes[index].frame.x - cascade.panes[index - 1].frame.x == 64)
            #expect(cascade.panes[index].frame.y - cascade.panes[index - 1].frame.y == 56)
        }
    }

    @Test func eachDisplayKeepsItsOwnLayouts() {
        var document = LayoutDocument()
        let addedHome = document.registerDisplay("home-monitor", name: "Home")
        let addedWork = document.registerDisplay("work-monitor", name: "Work")
        let addedAgain = document.registerDisplay("home-monitor", name: "Home")
        #expect(addedHome)
        #expect(addedWork)
        #expect(!addedAgain)

        // A newly connected display starts with the cascade.
        #expect(document.activeLayout(for: "home-monitor")?.name == "カスケード")
        #expect(document.layouts(for: "work-monitor").count == 1)

        // Editing on one display does not touch the other.
        var edited = document.activeLayout(for: "home-monitor")!
        edited.name = "自宅"
        document.upsertLayout(edited, for: "home-monitor")
        #expect(document.activeLayout(for: "home-monitor")?.name == "自宅")
        #expect(document.activeLayout(for: "work-monitor")?.name == "カスケード")

        // A new layout is appended to that display only and becomes active there.
        let writing = PaneLayout(name: "執筆")
        document.upsertLayout(writing, for: "work-monitor")
        #expect(document.layouts(for: "work-monitor").map(\.name) == ["カスケード", "執筆"])
        #expect(document.activeLayout(for: "work-monitor")?.id == writing.id)
        #expect(document.layouts(for: "home-monitor").count == 1)
    }

    @Test func activeLayoutFallsBackToFirstOfThatDisplay() {
        var document = LayoutDocument()
        document.registerDisplay("main", name: "Built-in")
        let second = PaneLayout(name: "配信")
        document.upsertLayout(second, for: "main")
        #expect(document.activeLayout(for: "main")?.id == second.id)

        document.removeLayout(id: second.id, for: "main")
        #expect(document.activeLayout(for: "main")?.name == "カスケード")
        #expect(document.activeLayout(for: "unknown") == nil)
    }

    @Test func registeringKnownDisplayUpdatesItsName() {
        var document = LayoutDocument()
        document.registerDisplay("ext", name: "")
        document.registerDisplay("ext", name: "LG HDR 4K")
        #expect(document.displays["ext"]?.name == "LG HDR 4K")
    }
}

@Suite struct LayoutStoreTests {
    private func temporaryStore() -> LayoutStore {
        let url = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
            .appending(path: "layouts.json")
        return LayoutStore(fileURL: url)
    }

    @Test func missingFileReturnsMissingOutcome() throws {
        let outcome = try temporaryStore().load()
        #expect(outcome == .missing)
    }

    @Test func roundTripV3() throws {
        let store = temporaryStore()
        var layout = PaneLayout(
            name: "執筆",
            referenceSize: PaneSize(width: 1728, height: 1117)
        )
        layout.addPane(frame: PaneRect(x: 160, y: 160, width: 480, height: 320))
        let document = LayoutDocument(displays: [
            "display-1": DisplayLayouts(name: "Built-in", layouts: [layout], activeLayoutID: layout.id),
        ])

        try store.save(document)
        let outcome = try store.load()

        #expect(outcome == .loaded(document))
    }

    @Test func v2FileIsCopiedToEveryRecordedDisplay() throws {
        let store = temporaryStore()
        try FileManager.default.createDirectory(
            at: store.fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let first = UUID()
        let second = UUID()
        let layout = { (id: UUID, name: String) in
            """
            {
              "id": "\(id.uuidString)", "name": "\(name)", "displayKey": "old",
              "referenceSize": { "width": 2560, "height": 1440 },
              "panes": [],
              "grid": { "size": 20, "snapsToGrid": true, "snapsToPanesAndEdges": true },
              "unit": "pt"
            }
            """
        }
        let v2JSON = """
        {
          "version": 2,
          "activeLayoutIDs": { "built-in": "\(first.uuidString)", "external": "\(second.uuidString)" },
          "layouts": [\(layout(first, "カスケード 1")), \(layout(second, "カスケード 2"))]
        }
        """
        try Data(v2JSON.utf8).write(to: store.fileURL)

        guard case .migrated(let document, let fromVersion) = try store.load() else {
            Issue.record("expected a migration")
            return
        }
        #expect(fromVersion == 2)
        #expect(document.version == LayoutDocument.currentVersion)
        #expect(document.layouts(for: "built-in").map(\.name) == ["カスケード 1", "カスケード 2"])
        #expect(document.layouts(for: "external").map(\.name) == ["カスケード 1", "カスケード 2"])
        #expect(document.activeLayout(for: "built-in")?.name == "カスケード 1")
        #expect(document.activeLayout(for: "external")?.name == "カスケード 2")
        // Copies are independent layouts.
        let builtInIDs = Set(document.layouts(for: "built-in").map(\.id))
        let externalIDs = Set(document.layouts(for: "external").map(\.id))
        #expect(builtInIDs.isDisjoint(with: externalIDs))
    }

    @Test func legacyV1FileIsDiscarded() throws {
        let store = temporaryStore()
        try FileManager.default.createDirectory(
            at: store.fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let v1JSON = """
        {
          "activeLayoutID": null,
          "layouts": [],
          "version": 1
        }
        """
        try Data(v1JSON.utf8).write(to: store.fileURL)

        let outcome = try store.load()
        #expect(outcome == .discardedLegacy(version: 1))
    }

    @Test func newerVersionIsRejected() throws {
        let store = temporaryStore()
        var document = LayoutDocument()
        document.version = LayoutDocument.currentVersion + 1
        try store.save(document)

        #expect(throws: LayoutStore.StoreError.unsupportedVersion(document.version)) {
            try store.load()
        }
    }

    @Test func malformedCurrentVersionThrowsDecodingError() throws {
        let store = temporaryStore()
        try FileManager.default.createDirectory(
            at: store.fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let brokenV3 = """
        {
          "version": 3,
          "displays": "not-an-object"
        }
        """
        try Data(brokenV3.utf8).write(to: store.fileURL)

        #expect(throws: DecodingError.self) {
            try store.load()
        }
    }

    @Test func moveAsideKeepsTheOldFileAndFreesThePath() throws {
        let store = temporaryStore()
        try FileManager.default.createDirectory(
            at: store.fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let broken = Data(#"{ "version": 3, "displays": "not-an-object" }"#.utf8)
        try broken.write(to: store.fileURL)
        let date = Date(timeIntervalSince1970: 0)

        let first = try #require(try store.moveAside(date: date))
        #expect(first.deletingLastPathComponent() == store.fileURL.deletingLastPathComponent())
        #expect(first.lastPathComponent.hasPrefix("layouts.broken-"))
        #expect(first.pathExtension == "json")
        #expect(try Data(contentsOf: first) == broken)
        #expect(try store.load() == .missing)

        // A second backup with the same timestamp gets its own name.
        try broken.write(to: store.fileURL)
        let second = try #require(try store.moveAside(date: date))
        #expect(second != first)
        #expect(FileManager.default.fileExists(atPath: first.path(percentEncoded: false)))
        #expect(FileManager.default.fileExists(atPath: second.path(percentEncoded: false)))

        // Saving afterwards writes a fresh, readable file.
        try store.save(LayoutDocument())
        #expect(try store.load() == .loaded(LayoutDocument()))
    }

    @Test func moveAsideWithoutFileReturnsNil() throws {
        #expect(try temporaryStore().moveAside() == nil)
    }
}

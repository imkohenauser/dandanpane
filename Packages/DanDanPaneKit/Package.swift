// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "DanDanPaneKit",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "PaneModel", targets: ["PaneModel"]),
        .library(name: "PaneGeometry", targets: ["PaneGeometry"]),
        .library(name: "WindowControl", targets: ["WindowControl"]),
    ],
    targets: [
        // Layouts, panes, the five pane colours, grid and JSON storage.
        .target(name: "PaneModel"),
        // Coordinate conversion and snapping. Pure functions, no AppKit.
        .target(name: "PaneGeometry", dependencies: ["PaneModel"]),
        // Accessibility (AX) wrappers for reading and moving other apps' windows.
        .target(name: "WindowControl"),
        .testTarget(name: "PaneModelTests", dependencies: ["PaneModel"]),
        .testTarget(name: "PaneGeometryTests", dependencies: ["PaneGeometry"]),
        .testTarget(name: "WindowControlTests", dependencies: ["WindowControl"]),
    ]
)

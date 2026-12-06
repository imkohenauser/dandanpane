#if DEBUG
import AppKit
import PaneGeometry
import PaneModel
import SwiftUI

/// Debug only: renders the overlay and editor with sample panes to PNGs
/// without needing screen-recording permission.
///
///     DanDanPane.app/Contents/MacOS/DanDanPane -RenderOverlaySnapshot /path/to/overlay.png
@MainActor
enum OverlaySnapshot {
    static let argumentKey = "RenderOverlaySnapshot"

    static func renderIfRequested() -> Bool {
        guard let path = UserDefaults.standard.string(forKey: argumentKey) else { return false }
        render(to: URL(filePath: path))
        return true
    }

    private static func render(to url: URL) {
        // 1512 × 982 (14-inch MacBook Pro default display size).
        let size = CGSize(width: PaneSize.viReference.width, height: PaneSize.viReference.height)
        let layout = DefaultLayouts.cascade()

        let state = OverlayState()
        state.layout = layout
        state.panes = layout.panes
        state.layoutNumber = 1
        state.displaySize = .viReference
        state.highlightedPaneID = layout.panes.dropFirst().first?.id

        let view = ZStack {
            LinearGradient(
                colors: [Color(white: 0.42), Color(white: 0.22)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            OverlayView(state: state)
        }
        .frame(width: size.width, height: size.height)
        .environment(\.colorScheme, .dark)

        write(view, to: url)
        renderEditor(layout: layout, size: size, to: url.deletingPathExtension().appendingPathExtension("editor.png"))
    }

    /// The editor with a pane selected, in light and dark, for checking rulers and grid.
    private static func renderEditor(layout: PaneLayout, size: CGSize, to url: URL) {
        let menuBar = 37.0
        for scheme in [ColorScheme.dark, .light] {
            let session = PaneEditorSession.editing(layout: layout, displaySize: .viReference, topInset: menuBar)
            let viewModel = EditorViewModel(
                session: session,
                layoutNumber: 1,
                visibleBounds: PaneRect(x: 0, y: menuBar, width: size.width, height: size.height - menuBar),
                backingScale: 2
            )
            let view = ZStack {
                LinearGradient(
                    colors: [Color(white: 0.55), Color(white: 0.3)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                EditorView(viewModel: viewModel, onCancel: {}, onSave: {})
            }
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, scheme)
            let suffix = scheme == .dark ? "dark" : "light"
            write(view, to: url.deletingPathExtension().appendingPathExtension("\(suffix).png"))
        }
    }

    private static func write(_ view: some View, to url: URL) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        if let image = renderer.nsImage,
           let tiff = image.tiffRepresentation,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: url)
        }
    }
}
#endif

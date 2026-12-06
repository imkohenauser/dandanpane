import AppKit

/// Owns the long-lived controllers and the actions the menu calls.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private(set) lazy var editor = EditorController(model: model)
    private(set) lazy var overlay = OverlayController()
    private lazy var dragSnap = DragSnapController(
        model: model,
        overlay: overlay,
        isEditorVisible: { [weak self] in self?.editor.isVisible ?? false }
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if OverlaySnapshot.renderIfRequested() {
            NSApp.terminate(nil)
            return
        }
        #endif
        dragSnap.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        dragSnap.stop()
    }

    // MARK: Menu actions

    func editActiveLayout() {
        overlay.hide()
        editor.openForActiveLayout()
    }

    func createLayout() {
        overlay.hide()
        editor.openNewLayout()
    }
}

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

    /// Asks, then removes the layout applied to the display under the cursor (the one the menu lists).
    func deleteActiveLayout() {
        guard !editor.isVisible else { return }
        model.updateCursorDisplay()
        let displayKey = model.cursorDisplayKey
        guard let layout = model.activeLayout(on: displayKey) else { return }
        overlay.hide()

        NSApp.activate()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "レイアウト「\(layout.name)」を削除しますか？"
        alert.informativeText = "このディスプレイのレイアウト一覧から削除します。この操作は取り消せません。"
        alert.addButton(withTitle: "削除")
        alert.addButton(withTitle: "キャンセル")
        alert.buttons.first?.hasDestructiveAction = true
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        model.deleteLayout(layout.id, on: displayKey)
    }
}

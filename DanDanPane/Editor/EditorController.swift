import AppKit
import Observation
import PaneGeometry
import PaneModel
import SwiftUI

/// Observable adapter around `PaneEditorSession` for SwiftUI views.
@MainActor
@Observable
final class EditorViewModel {
    private(set) var session: PaneEditorSession
    let layoutNumber: Int
    let visibleBounds: PaneRect
    let backingScale: Double

    init(
        session: PaneEditorSession,
        layoutNumber: Int,
        visibleBounds: PaneRect,
        backingScale: Double
    ) {
        self.session = session
        self.layoutNumber = layoutNumber
        self.visibleBounds = visibleBounds
        self.backingScale = backingScale
    }

    func selectPane(_ id: Pane.ID?) {
        session.selectPane(id)
    }

    func addDefaultPane() {
        session.addPane(in: visibleBounds)
    }

    func addPane(frame: PaneRect) {
        session.addPane(frame: frame)
    }

    func duplicateSelectedPane() {
        session.duplicateSelectedPane()
    }

    func deleteSelectedPane() {
        session.deleteSelectedPane()
    }

    func reorderPane(id: Pane.ID, to destination: Int) {
        session.reorderPane(id: id, to: destination)
    }

    func updateSelectedPaneName(_ name: String) {
        session.updateSelectedPaneName(name)
    }

    func updateSelectedPaneColor(_ color: PaneColor) {
        session.updateSelectedPaneColor(color)
    }

    func updateSelectedPaneFrame(_ frame: PaneRect) {
        session.updateSelectedPaneFrame(frame)
    }

    func movePane(id: Pane.ID, from initial: PaneRect, translation: CGSize) {
        let others = session.workingLayout.panes.filter { $0.id != id }
        let moved = EditorSnapping.moved(
            initial,
            deltaX: translation.width,
            deltaY: translation.height,
            grid: session.workingLayout.grid,
            otherPanes: others,
            screenSize: session.displaySize,
            topInset: session.topInset
        )
        session.updatePaneFrame(id: id, frame: moved)
    }

    func resizePane(id: Pane.ID, from initial: PaneRect, handle: ResizeHandle, translation: CGSize) {
        let others = session.workingLayout.panes.filter { $0.id != id }
        let resized = EditorSnapping.resized(
            initial,
            handle: handle,
            deltaX: translation.width,
            deltaY: translation.height,
            grid: session.workingLayout.grid,
            otherPanes: others,
            screenSize: session.displaySize,
            topInset: session.topInset
        )
        session.updatePaneFrame(id: id, frame: resized)
    }

    func previewDrawnPane(from anchor: CGPoint, to current: CGPoint) -> PaneRect {
        EditorSnapping.drawn(
            from: anchor,
            to: current,
            grid: session.workingLayout.grid,
            otherPanes: session.workingLayout.panes,
            screenSize: session.displaySize,
            topInset: session.topInset
        )
    }

    func nudgeSelectedPane(dx: Double, dy: Double) {
        session.nudgeSelectedPane(dx: dx, dy: dy)
    }

    func updateLayoutName(_ name: String) {
        session.updateLayoutName(name)
    }

    func setGridSize(_ size: Double) {
        session.setGridSize(size)
    }

    func setSnapsToGrid(_ enabled: Bool) {
        session.setSnapsToGrid(enabled)
    }

    func setSnapsToPanesAndEdges(_ enabled: Bool) {
        session.setSnapsToPanesAndEdges(enabled)
    }

    func setUnit(_ unit: LengthUnit) {
        session.setUnit(unit)
    }
}

/// Owns the full-screen editor panels and manages open / save / cancel transitions.
///
/// ⌘E opens one panel per display, each editing the layout applied there.
/// Save and cancel act on every display at once.
@MainActor
final class EditorController {
    /// One display taking part in the editing session.
    private struct DisplayEditor {
        let displayKey: String
        let panel: EditorPanel
        let viewModel: EditorViewModel
    }

    private let model: AppModel
    private var displays: [DisplayEditor] = []
    private var isConfirmingDiscard = false

    init(model: AppModel) {
        self.model = model
    }

    var isVisible: Bool {
        displays.contains { $0.panel.isVisible }
    }

    private var editableViewModels: [EditorViewModel] {
        displays.map(\.viewModel)
    }

    /// Opens the editor on every display, each with the layout applied to it (⌘E).
    /// Each display has its own layouts, so every panel is editable.
    func openForActiveLayout() {
        guard !isVisible else { return }
        model.registerConnectedDisplays()
        for screen in NSScreen.screens {
            let displayKey = ScreenGeometry.displayKey(of: screen)
            guard let layout = model.activeLayout(on: displayKey) else { continue }
            let session = PaneEditorSession.editing(
                layout: layout,
                displaySize: ScreenGeometry.paneSize(of: screen),
                topInset: ScreenGeometry.menuBarHeight(of: screen)
            )
            let number = model.number(of: layout, on: displayKey)
            displays.append(present(viewModel: makeViewModel(session: session, layoutNumber: number, on: screen), on: screen))
        }
        activate(preferring: ScreenGeometry.screenUnderCursor)
    }

    /// Opens the editor with a brand-new empty layout named "名称未設定" on the display
    /// under the cursor only. It is added to that display's list.
    func openNewLayout() {
        guard !isVisible, let screen = ScreenGeometry.screenUnderCursor else { return }
        let displayKey = ScreenGeometry.displayKey(of: screen)
        let session = PaneEditorSession.creatingNew(
            displaySize: ScreenGeometry.paneSize(of: screen),
            topInset: ScreenGeometry.menuBarHeight(of: screen)
        )
        let number = model.layouts(on: displayKey).count + 1
        displays.append(present(viewModel: makeViewModel(session: session, layoutNumber: number, on: screen), on: screen))
        activate(preferring: screen)
    }

    func save() {
        guard !displays.isEmpty else { return }
        // Commit any active TextField edit before reading the sessions.
        for display in displays {
            display.panel.makeFirstResponder(nil)
        }
        let edits = displays.map { display in
            (layout: display.viewModel.session.commit(), displayKey: display.displayKey)
        }
        model.saveEditedLayouts(edits)
        close()
    }

    func requestCancel() {
        guard !displays.isEmpty, !isConfirmingDiscard else { return }
        for display in displays {
            display.panel.makeFirstResponder(nil)
        }

        let changed = editableViewModels.filter(\.session.hasUnsavedChanges)
        guard !changed.isEmpty, let sheetHost = NSApp.keyWindow as? EditorPanel ?? displays.first?.panel else {
            close()
            return
        }

        isConfirmingDiscard = true
        let isOnlyNewLayout = editableViewModels.count == 1 && changed.first?.session.isNewLayout == true
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "保存していない変更を破棄しますか？"
        alert.informativeText = isOnlyNewLayout
            ? "キャンセルすると、この新規レイアウトは作成されません。"
            : "すべてのディスプレイの編集内容は保存されず、元のレイアウトに戻ります。"
        alert.addButton(withTitle: "変更を破棄")
        alert.addButton(withTitle: "編集を続ける")
        alert.beginSheetModal(for: sheetHost) { [weak self] response in
            Task { @MainActor in
                guard let self else { return }
                self.isConfirmingDiscard = false
                if response == .alertFirstButtonReturn {
                    self.close()
                }
            }
        }
    }

    func close() {
        for display in displays {
            display.panel.orderOut(nil)
            display.panel.contentView = nil
        }
        displays.removeAll()
        isConfirmingDiscard = false
    }

    // MARK: Panels

    private func makeViewModel(session: PaneEditorSession, layoutNumber: Int, on screen: NSScreen) -> EditorViewModel {
        EditorViewModel(
            session: session,
            layoutNumber: layoutNumber,
            visibleBounds: ScreenGeometry.visiblePaneBounds(of: screen),
            backingScale: Double(screen.backingScaleFactor)
        )
    }

    private func present(viewModel: EditorViewModel, on screen: NSScreen) -> DisplayEditor {
        let panel = makePanel(for: viewModel, on: screen)
        panel.contentView = NSHostingView(
            rootView: EditorView(
                viewModel: viewModel,
                onCancel: { [weak self] in self?.requestCancel() },
                onSave: { [weak self] in self?.save() }
            )
        )
        return DisplayEditor(displayKey: ScreenGeometry.displayKey(of: screen), panel: panel, viewModel: viewModel)
    }

    private func activate(preferring screen: NSScreen?) {
        NSApp.activate()
        let key = displays.first { $0.panel.screen == screen } ?? displays.first
        for display in displays where display.panel !== key?.panel {
            display.panel.orderFrontRegardless()
        }
        key?.panel.makeKeyAndOrderFront(nil)
    }

    private func makePanel(for viewModel: EditorViewModel, on screen: NSScreen) -> EditorPanel {
        let panel = EditorPanel()
        panel.setFrame(screen.frame, display: false)
        panel.onSave = { [weak self] in self?.save() }
        panel.onCancel = { [weak self] in self?.requestCancel() }
        panel.onDelete = { [weak viewModel] in viewModel?.deleteSelectedPane() }
        panel.onDuplicate = { [weak viewModel] in viewModel?.duplicateSelectedPane() }
        panel.onNudge = { [weak viewModel] dx, dy, shift in
            guard let viewModel else { return }
            let step = shift ? viewModel.session.workingLayout.grid.size : 1
            viewModel.nudgeSelectedPane(dx: dx * step, dy: dy * step)
        }
        return panel
    }
}


/// Interactive full-screen panel for the layout editor.
final class EditorPanel: NSPanel {
    var onSave: (() -> Void)?
    var onCancel: (() -> Void)?
    var onDelete: (() -> Void)?
    var onDuplicate: (() -> Void)?
    var onNudge: ((Double, Double, Bool) -> Void)?

    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless],
            backing: .buffered,
            defer: true
        )
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    private var isEditingText: Bool {
        firstResponder is NSTextView
    }

    override func cancelOperation(_ sender: Any?) {
        if isEditingText {
            makeFirstResponder(nil)
        } else {
            onCancel?()
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard let chars = event.charactersIgnoringModifiers?.lowercased() else {
            return super.performKeyEquivalent(with: event)
        }

        if flags == .command && chars == "s" {
            onSave?()
            return true
        }
        if flags == .command && chars == "d" && !isEditingText {
            onDuplicate?()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if isEditingText {
            super.keyDown(with: event)
            return
        }

        let shift = event.modifierFlags.contains(.shift)
        switch event.keyCode {
        case 53: // esc
            onCancel?()
        case 51, 117: // delete / forward delete
            onDelete?()
        case 123: // left
            onNudge?(-1, 0, shift)
        case 124: // right
            onNudge?(1, 0, shift)
        case 125: // down
            onNudge?(0, 1, shift)
        case 126: // up
            onNudge?(0, -1, shift)
        default:
            super.keyDown(with: event)
        }
    }
}

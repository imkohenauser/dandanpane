import AppKit
import Observation
import OSLog
import PaneGeometry
import PaneModel
import ServiceManagement
import WindowControl

/// App-wide state: saved layouts, the Accessibility grant and the login item.
@MainActor
@Observable
final class AppModel {
    private(set) var document: LayoutDocument
    private(set) var isAccessibilityTrusted: Bool
    private(set) var launchesAtLogin: Bool

    /// Set when layouts.json could not be read. Saving stays off so the file is not overwritten.
    private(set) var hasLayoutLoadError = false

    /// Where the unreadable layouts.json was moved by `recoverFromLayoutLoadError()`.
    private(set) var layoutBackupURL: URL?

    /// The display under the mouse cursor. The menu's list, checkmarks and delete act on it.
    private(set) var cursorDisplayKey: String

    @ObservationIgnored private let store: LayoutStore
    @ObservationIgnored private var screenObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var permissionObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var workspaceObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var accessibilityPollTask: Task<Void, Never>?
    @ObservationIgnored private let logger = Logger(subsystem: "com.imkohenauser.dandanpane", category: "AppModel")

    init(
        store: LayoutStore = LayoutStore(fileURL: LayoutStore.defaultFileURL()),
        initialDisplayKey: String = ScreenGeometry.displayKeyUnderCursor
    ) {
        self.store = store
        self.cursorDisplayKey = initialDisplayKey
        var shouldSaveInitial = false
        do {
            switch try store.load() {
            case .loaded(let loaded):
                document = loaded
            case .missing:
                document = LayoutDocument()
                shouldSaveInitial = true
            case .migrated(let migrated, let fromVersion):
                logger.info("Migrated layouts.json v\(fromVersion, privacy: .public) to v\(LayoutDocument.currentVersion, privacy: .public)")
                document = migrated
                shouldSaveInitial = true
            case .discardedLegacy(let version):
                logger.info("Discarded legacy layouts.json v\(version, privacy: .public); seeding v\(LayoutDocument.currentVersion, privacy: .public)")
                document = LayoutDocument()
                shouldSaveInitial = true
            }
        } catch {
            document = LayoutDocument()
            hasLayoutLoadError = true
            let failure = error as NSError
            logger.error("Could not load layouts (\(failure.domain, privacy: .public), code \(failure.code, privacy: .public))")
        }
        isAccessibilityTrusted = AccessibilityPermission.isTrusted
        launchesAtLogin = SMAppService.mainApp.status == .enabled

        if !hasLayoutLoadError {
            let registered = registerConnectedDisplays(saving: false)
            if shouldSaveInitial || registered {
                save()
            }
        }

        // A display was connected, disconnected or rearranged: recognise new monitors.
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.registerConnectedDisplays()
                self.updateCursorDisplay()
            }
        }

        permissionObserver = DistributedNotificationCenter.default().addObserver(
            forName: AccessibilityPermission.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // The trust value is updated shortly after the notification arrives.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(300))
                self?.refreshAccessibility()
            }
        }

        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshAccessibility()
            }
        }

        startAccessibilityPollingIfNeeded()
    }

    // MARK: Layouts

    /// Records the display under the cursor. Cheap to call on every mouse move.
    func updateCursorDisplay(_ displayKey: String = ScreenGeometry.displayKeyUnderCursor) {
        if cursorDisplayKey != displayKey {
            cursorDisplayKey = displayKey
        }
    }

    /// Gives every connected display seen for the first time its own list, seeded with the
    /// cascade. Known displays keep their layouts. Returns whether the document changed.
    @discardableResult
    func registerConnectedDisplays(saving: Bool = true) -> Bool {
        guard !hasLayoutLoadError else { return false }
        var updated = document
        for screen in NSScreen.screens {
            let key = ScreenGeometry.displayKey(of: screen)
            if updated.registerDisplay(key, name: screen.localizedName) {
                logger.info("Recognised a new display: \(screen.localizedName, privacy: .private)")
            }
        }
        guard updated != document else { return false }
        document = updated
        if saving {
            save()
        }
        return true
    }

    /// Whether any connected or remembered display has a layout to edit.
    var hasAnyLayout: Bool {
        document.displays.values.contains { !$0.layouts.isEmpty }
    }

    /// The layouts of the display under the cursor, in menu order.
    var cursorLayouts: [PaneLayout] {
        layouts(on: cursorDisplayKey)
    }

    func layouts(on displayKey: String) -> [PaneLayout] {
        document.layouts(for: displayKey)
    }

    /// The layout applied to the display under the cursor.
    var activeLayout: PaneLayout? {
        activeLayout(on: cursorDisplayKey)
    }

    /// The layout applied to `displayKey`; the first of its layouts if none is recorded.
    func activeLayout(on displayKey: String) -> PaneLayout? {
        document.activeLayout(for: displayKey)
    }

    /// 1-based position in that display's menu list, which is also the ⌃⌥n number.
    func number(of layout: PaneLayout, on displayKey: String) -> Int {
        let layouts = layouts(on: displayKey)
        return (layouts.firstIndex { $0.id == layout.id } ?? layouts.count) + 1
    }

    /// Applies a layout to the display under the cursor.
    func activate(_ layoutID: PaneLayout.ID) {
        updateCursorDisplay()
        activate(layoutID, on: cursorDisplayKey)
    }

    func activate(_ layoutID: PaneLayout.ID, on displayKey: String) {
        document.setActiveLayout(layoutID, for: displayKey)
        save()
    }

    /// Removes a layout from one display's list. If it was applied there, the first remaining
    /// layout of that display takes over.
    func deleteLayout(_ layoutID: PaneLayout.ID, on displayKey: String) {
        document.removeLayout(id: layoutID, for: displayKey)
        save()
    }

    /// Saves the results of an editing session into each display's own list. A new layout
    /// is appended and applied to that display; an existing one is updated in place.
    func saveEditedLayouts(_ edits: [(layout: PaneLayout, displayKey: String)]) {
        guard !edits.isEmpty else { return }
        for edit in edits {
            document.upsertLayout(edit.layout, for: edit.displayKey)
        }
        save()
    }

    /// Moves the unreadable layouts.json aside (it is kept next to the new file) and turns saving
    /// back on. Layouts made since launch are kept, and every connected display gets its defaults.
    func recoverFromLayoutLoadError() {
        guard hasLayoutLoadError else { return }
        do {
            layoutBackupURL = try store.moveAside()
        } catch {
            let failure = error as NSError
            logger.error("Could not move layouts aside (\(failure.domain, privacy: .public), code \(failure.code, privacy: .public))")
            return
        }
        hasLayoutLoadError = false
        registerConnectedDisplays(saving: false)
        save()
    }

    private func save() {
        guard !hasLayoutLoadError else { return }
        do {
            try store.save(document)
        } catch {
            let failure = error as NSError
            logger.error("Could not save layouts (\(failure.domain, privacy: .public), code \(failure.code, privacy: .public))")
        }
    }

    // MARK: Accessibility

    func refreshAccessibility() {
        let trusted = AccessibilityPermission.isTrusted
        if isAccessibilityTrusted != trusted {
            isAccessibilityTrusted = trusted
        }
        if trusted {
            accessibilityPollTask?.cancel()
            accessibilityPollTask = nil
        } else {
            startAccessibilityPollingIfNeeded()
        }
    }

    func requestAccessibility() {
        NSApp.activate()
        if !AccessibilityPermission.requestWithPrompt() {
            openAccessibilitySettings()
        }
        refreshAccessibility()
    }

    func openAccessibilitySettings() {
        NSWorkspace.shared.open(AccessibilityPermission.settingsURL)
    }

    /// Polls while permission is missing because `com.apple.accessibility.api` is not always
    /// delivered immediately after toggling in System Settings. Stops automatically once granted.
    private func startAccessibilityPollingIfNeeded() {
        guard !isAccessibilityTrusted, accessibilityPollTask == nil else { return }
        accessibilityPollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { break }
                if AccessibilityPermission.isTrusted {
                    self.isAccessibilityTrusted = true
                    self.accessibilityPollTask = nil
                    break
                }
            }
        }
    }

    // MARK: Login item

    func setLaunchesAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            let failure = error as NSError
            logger.error("Could not change login item (\(failure.domain, privacy: .public), code \(failure.code, privacy: .public))")
        }
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }
}

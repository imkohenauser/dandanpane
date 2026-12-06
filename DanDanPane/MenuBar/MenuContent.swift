import PaneModel
import SwiftUI

/// The menu bar menu.
///
/// Key equivalents on these items only work while the menu is open, so layouts carry no
/// ⌃⌥n shortcut here; system-wide shortcuts need a global hot key (see README, 今後の予定).
struct MenuContent: View {
    let app: AppDelegate
    @Environment(\.openSettings) private var openSettings

    private var model: AppModel { app.model }

    var body: some View {
        if model.hasLayoutLoadError {
            Button("レイアウトを読み込めませんでした…") {
                NSApp.activate()
                openSettings()
            }
            Divider()
        }

        if !model.isAccessibilityTrusted {
            Button("アクセシビリティ設定") {
                model.requestAccessibility()
            }
            Divider()
        }

        Section("レイアウト") {
            if model.cursorLayouts.isEmpty {
                Text("レイアウトはまだありません")
            }
            ForEach(model.cursorLayouts) { layout in
                Toggle(layout.name, isOn: isActive(layout))
            }
            Button("新規レイアウト…") {
                app.createLayout()
            }
            .keyboardShortcut("n")
        }

        Divider()

        Button("レイアウトを編集…") {
            app.editActiveLayout()
        }
        .keyboardShortcut("e")
        .disabled(!model.hasAnyLayout)

        Button("レイアウトを削除…") {
            // Let the menu finish closing before the confirmation alert runs modally.
            Task { @MainActor in
                app.deleteActiveLayout()
            }
        }
        .disabled(model.activeLayout == nil)

        Divider()

        Toggle("ログイン時に起動", isOn: Binding(
            get: { model.launchesAtLogin },
            set: { model.setLaunchesAtLogin($0) }
        ))
        Button("環境設定…") {
            NSApp.activate()
            openSettings()
        }
        .keyboardShortcut(",")
        Button("DanDanPane を終了") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }

    private func isActive(_ layout: PaneLayout) -> Binding<Bool> {
        Binding(
            get: { model.activeLayout?.id == layout.id },
            set: { if $0 { model.activate(layout.id) } }
        )
    }
}

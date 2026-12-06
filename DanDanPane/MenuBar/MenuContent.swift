import PaneModel
import SwiftUI

/// The menu bar menu.
struct MenuContent: View {
    let app: AppDelegate
    @Environment(\.openSettings) private var openSettings

    private var model: AppModel { app.model }

    var body: some View {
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
            ForEach(Array(model.cursorLayouts.enumerated()), id: \.element.id) { index, layout in
                Toggle(layout.name, isOn: isActive(layout))
                    .keyboardShortcut(Self.shortcut(forLayoutAt: index))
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

    /// ⌃⌥1 … ⌃⌥9 for the first nine layouts.
    static func shortcut(forLayoutAt index: Int) -> KeyboardShortcut? {
        guard (0..<9).contains(index) else { return nil }
        return KeyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: [.control, .option])
    }
}

import SwiftUI

@main
struct DanDanPaneApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent(app: appDelegate)
        } label: {
            Image("MenuBarIcon")
                .accessibilityLabel("DanDanPane")
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView(model: appDelegate.model)
        }
    }
}

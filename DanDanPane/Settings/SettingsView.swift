import SwiftUI

struct SettingsView: View {
    let model: AppModel

    var body: some View {
        Form {
            Section("一般") {
                Toggle("ログイン時に起動", isOn: Binding(
                    get: { model.launchesAtLogin },
                    set: { model.setLaunchesAtLogin($0) }
                ))
            }

            Section("アクセシビリティ") {
                LabeledContent("ウインドウの操作") {
                    if model.isAccessibilityTrusted {
                        HStack(spacing: 10) {
                            Label("許可済み", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.secondary)
                            Button("設定を開く…") { model.openAccessibilitySettings() }
                        }
                    } else {
                        Button("許可…") { model.requestAccessibility() }
                    }
                }
                Text("他のアプリのウインドウを枠に合わせて動かすために使います。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if model.hasLayoutLoadError {
                Section("保存データ") {
                    Text("レイアウトを読み込めませんでした。上書きを防ぐため、保存を停止しています。")
                }
            }

            Section {
                LabeledContent("バージョン", value: Self.versionString)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { model.refreshAccessibility() }
    }

    private static var versionString: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return "\(version) (\(build))"
    }
}

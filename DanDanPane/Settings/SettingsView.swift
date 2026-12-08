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
                    Text("ファイルを退避すると保存を再開します。元のファイルは同じフォルダに残り、起動後に作ったレイアウトはそのまま保存されます。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("ファイルを退避して保存を再開") {
                        model.recoverFromLayoutLoadError()
                    }
                }
            } else if let backup = model.layoutBackupURL {
                Section("保存データ") {
                    LabeledContent("退避したファイル") {
                        HStack(spacing: 10) {
                            Text(backup.lastPathComponent)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Button("Finder で表示") {
                                NSWorkspace.shared.activateFileViewerSelecting([backup])
                            }
                        }
                    }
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

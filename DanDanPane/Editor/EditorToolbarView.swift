import PaneGeometry
import PaneModel
import SwiftUI

/// Bottom-center floating toolbar in the pane editor.
struct EditorToolbarView: View {
    let layout: PaneLayout
    let layoutNumber: Int
    let backingScale: Double
    let onAddPane: () -> Void
    let onChangeLayoutName: (String) -> Void
    let onChangeGridSize: (Double) -> Void
    let onChangeUnit: (LengthUnit) -> Void
    let onCancel: () -> Void
    let onSave: () -> Void

    @State private var isEditingName = false
    @State private var isHoveringName = false
    @FocusState private var isNameFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onAddPane) {
                Label("枠を追加", systemImage: "plus")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)

            toolbarDivider

            // Layout identity chip: click name to edit inline (saved on 保存 / ⌘S).
            HStack(spacing: 8) {
                LayoutThumbnail(layout: layout)
                    .frame(width: 32, height: 20)
                Text("\(layoutNumber)")
                    .font(BrandTypography.numeral(size: 12, weight: .semibold))
                    .foregroundStyle(Color("ui/text"))

                if isEditingName {
                    TextField("レイアウト名", text: Binding(
                        get: { layout.name },
                        set: { onChangeLayoutName($0) }
                    ))
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color("ui/text"))
                    .padding(.horizontal, 6)
                    .frame(width: 140, height: 24)
                    .background(Color("ui/separator").opacity(0.35), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color.accentColor, lineWidth: 1.5)
                    }
                    .focused($isNameFocused)
                    .onSubmit {
                        isEditingName = false
                    }
                    .onChange(of: isNameFocused) { _, focused in
                        if !focused {
                            isEditingName = false
                        }
                    }
                } else {
                    Button {
                        isEditingName = true
                        isNameFocused = true
                    } label: {
                        Text(layout.name.isEmpty ? "名称未設定" : layout.name)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color("ui/text"))
                            .lineLimit(1)
                            .padding(.horizontal, 6)
                            .frame(height: 24)
                            .background(
                                isHoveringName ? Color("ui/separator").opacity(0.45) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                    .onHover { isHoveringName = $0 }
                    .help("クリックしてレイアウト名を変更")
                }
            }
            .padding(.horizontal, 4)

            toolbarDivider

            // Grid pitch menu
            Menu {
                ForEach(EditorSnapping.gridPitchOptions, id: \.self) { pitch in
                    Button {
                        onChangeGridSize(pitch)
                    } label: {
                        HStack {
                            Text("\(BrandTypography.formatValue(pitch, unit: layout.unit, backingScale: backingScale)) \(layout.unit.rawValue)")
                            if layout.grid.size == pitch {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text("グリッド")
                        .font(.system(size: 12))
                        .foregroundStyle(Color("ui/text-secondary"))
                    Text("\(BrandTypography.formatValue(layout.grid.size, unit: layout.unit, backingScale: backingScale)) \(layout.unit.rawValue)")
                        .font(BrandTypography.numeral(size: 12, weight: .medium))
                        .foregroundStyle(Color("ui/text"))
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            // Unit segmented switch (pt / px)
            Picker("単位", selection: Binding(
                get: { layout.unit },
                set: { onChangeUnit($0) }
            )) {
                Text("pt").tag(LengthUnit.pt)
                Text("px").tag(LengthUnit.px)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 78)

            toolbarDivider

            Button("キャンセル", action: onCancel)
                .buttonStyle(.bordered)
                .controlSize(.regular)

            Button("保存", action: onSave)
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color("ui/separator"), lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.24), radius: 18, y: 6)
    }

    private var toolbarDivider: some View {
        Rectangle()
            .fill(Color("ui/separator"))
            .frame(width: 1, height: 20)
    }
}

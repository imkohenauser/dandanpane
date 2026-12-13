import PaneGeometry
import PaneModel
import SwiftUI

/// Right-side floating inspector in the pane editor.
struct EditorInspectorView: View {
    let viewModel: EditorViewModel
    let backingScale: Double
    let onDragInspector: (CGSize) -> Void
    let onEndDragInspector: () -> Void

    @State private var xText = ""
    @State private var yText = ""
    @State private var wText = ""
    @State private var hText = ""
    @FocusState private var focusedField: MetricField?
    @State private var paneDrag: PaneListDrag?

    private static let paneRowHeight: CGFloat = 26
    private static let paneRowSpacing: CGFloat = 4
    private static let paneListSpace = "inspectorPaneList"

    fileprivate enum MetricField: Hashable {
        case name, x, y, width, height
    }

    private var layout: PaneLayout { viewModel.session.workingLayout }
    private var selectedPane: Pane? { viewModel.session.selectedPane }
    private var selectedIndex: Int? { viewModel.session.selectedPaneIndex }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(coordinateSpace: .named("editorCanvas"))
                        .onChanged { value in
                            onDragInspector(value.translation)
                        }
                        .onEnded { _ in
                            onEndDragInspector()
                        }
                )

            if let pane = selectedPane, let index = selectedIndex {
                nameSection(pane: pane, number: index + 1)
                colorSection(selected: pane.color)
                positionSection(frame: pane.frame)
                sizeSection(frame: pane.frame)
            } else {
                Text("枠を選択するか、「＋ 枠を追加」またはドラッグで作成してください。")
                    .font(.system(size: 12))
                    .foregroundStyle(Color("ui/text-secondary"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            }

            snappingSection
            paneListSection

            if selectedPane != nil {
                actionRow
            }
        }
        .padding(16)
        .frame(width: 288)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color("ui/separator"), lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.28), radius: 22, y: 8)
        .onAppear(perform: syncMetricStrings)
        .onChange(of: viewModel.session.selectedPaneID) { _, _ in syncMetricStrings() }
        .onChange(of: selectedPane?.frame) { _, _ in
            if focusedField == nil || focusedField == .name {
                syncMetricStrings()
            }
        }
        .onChange(of: layout.unit) { _, _ in syncMetricStrings() }
        .onChange(of: focusedField) { oldValue, _ in
            if let oldValue, oldValue != .name {
                commitMetricField(oldValue)
            }
        }
    }

    // MARK: - Sections

    private var header: some View {
        HStack {
            Text("インスペクタ")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color("ui/text"))
            Spacer()
            Text(counterText)
                .font(BrandTypography.numeral(size: 11, weight: .medium))
                .foregroundStyle(Color("ui/text-secondary"))
        }
    }

    private var counterText: String {
        let total = layout.panes.count
        if let index = selectedIndex {
            return "枠 \(index + 1) / \(total)"
        }
        return "枠 \(total)"
    }

    private func nameSection(pane: Pane, number: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("名前")
            HStack(spacing: 8) {
                Text("\(number)")
                    .font(BrandTypography.numeral(size: 12, weight: .semibold))
                    .foregroundStyle(Color("ui/text"))
                    .frame(width: 28, height: 28)
                    .background(Color("ui/separator").opacity(0.45), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                TextField("枠の名前", text: Binding(
                    get: { pane.name },
                    set: { viewModel.updateSelectedPaneName($0) }
                ))
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(Color("ui/text"))
                .padding(.horizontal, 8)
                .frame(height: 28)
                .background(fieldBackground, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(focusedField == .name ? Color.accentColor : Color("ui/separator"), lineWidth: focusedField == .name ? 1.5 : 0.5)
                }
                .focused($focusedField, equals: .name)
            }
        }
    }

    private func colorSection(selected: PaneColor) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("色")
            HStack(spacing: 0) {
                ForEach(PaneColor.allCases, id: \.self) { color in
                    let isSelected = color == selected
                    Button {
                        viewModel.updateSelectedPaneColor(color)
                    } label: {
                        VStack(spacing: 4) {
                            ZStack {
                                Circle()
                                    .strokeBorder(
                                        isSelected ? Color.accentColor : .clear,
                                        lineWidth: 2
                                    )
                                    .frame(width: 34, height: 34)
                                Circle()
                                    .fill(Color(paneColor: color))
                                    .frame(width: 26, height: 26)
                                    .overlay {
                                        Circle()
                                            .strokeBorder(Color("ui/separator"), lineWidth: color == .white || color == .black ? 0.75 : 0)
                                    }
                            }
                            Text(color.displayName)
                                .font(.system(size: 11))
                                .foregroundStyle(isSelected ? Color("ui/text") : Color("ui/text-secondary"))
                        }
                    }
                    .buttonStyle(.plain)
                    // The selection ring already shows the current colour; a keyboard focus ring
                    // on the first swatch reads as a second selection.
                    .focusable(false)
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func positionSection(frame: PaneRect) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("位置")
            HStack(spacing: 8) {
                metricField(label: "X", text: $xText, points: frame.x, field: .x)
                metricField(label: "Y", text: $yText, points: frame.y, field: .y)
            }
        }
    }

    private func sizeSection(frame: PaneRect) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("サイズ")
            HStack(spacing: 8) {
                metricField(label: "W", text: $wText, points: frame.width, field: .width)
                metricField(label: "H", text: $hText, points: frame.height, field: .height)
            }
        }
    }

    private func metricField(label: String, text: Binding<String>, points: Double, field: MetricField) -> some View {
        let companionUnit = BrandTypography.secondaryUnit(for: layout.unit)
        let companionText = "\(BrandTypography.formatValue(points, unit: companionUnit, backingScale: backingScale)) \(companionUnit.rawValue)"
        let isFocused = focusedField == field

        return HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color("ui/text-secondary"))
                .frame(width: 14, alignment: .leading)

            TextField("", text: text)
                .textFieldStyle(.plain)
                .font(BrandTypography.numeral(size: 12, weight: .semibold))
                .foregroundStyle(Color("ui/text"))
                .focused($focusedField, equals: field)
                .onSubmit {
                    commitMetricField(field)
                    focusedField = nil
                }
                // ↑ / ↓ step the value by 1 pt, or 10 pt with ⇧; held keys repeat.
                .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                    let direction: Double = press.key == .upArrow ? 1 : -1
                    let step: Double = press.modifiers.contains(.shift) ? 10 : 1
                    stepMetricField(field, by: direction * step)
                    return .handled
                }

            Spacer(minLength: 2)

            Text(companionText)
                .font(BrandTypography.numeral(size: 9, weight: .regular))
                .foregroundStyle(Color("ui/text-secondary"))
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(fieldBackground, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(isFocused ? Color.accentColor : Color("ui/separator"), lineWidth: isFocused ? 1.5 : 0.5)
        }
    }

    private var snappingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("吸着")
            snappingToggle("グリッドに吸着", isOn: Binding(
                get: { layout.grid.snapsToGrid },
                set: { viewModel.setSnapsToGrid($0) }
            ))
            snappingToggle("他の枠・画面端に吸着", isOn: Binding(
                get: { layout.grid.snapsToPanesAndEdges },
                set: { viewModel.setSnapsToPanesAndEdges($0) }
            ))
        }
    }

    /// Label on the left, switch pushed to the trailing edge (space-between).
    private func snappingToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(Color("ui/text"))
            Spacer(minLength: 0)
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
        }
    }

    private var paneListSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("枠")
            ScrollView {
                VStack(spacing: Self.paneRowSpacing) {
                    ForEach(Array(layout.panes.enumerated()), id: \.element.id) { index, pane in
                        paneRow(pane, index: index)
                    }
                }
                .coordinateSpace(.named(Self.paneListSpace))
                .padding(.vertical, 2)
            }
            .frame(maxHeight: 140)
        }
    }

    /// One row of the 枠 list. Pressing it selects the pane and lifts the row; dragging it
    /// up or down changes the stacking order (rows lower in the list are drawn on top).
    private func paneRow(_ pane: Pane, index: Int) -> some View {
        let isSelected = pane.id == viewModel.session.selectedPaneID
        let isLifted = paneDrag?.id == pane.id
        let offset = paneRowOffset(index: index, id: pane.id)

        return HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Color(paneColor: pane.color))
                .overlay {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .strokeBorder(Color("ui/separator"), lineWidth: pane.color == .white ? 0.5 : 0)
                }
                .frame(width: 14, height: 9)
            Text("\(index + 1)")
                .font(BrandTypography.numeral(size: 12, weight: .semibold))
                .foregroundStyle(isSelected ? .white : Color("ui/text"))
            Text(pane.name)
                .font(.system(size: 12))
                .foregroundStyle(isSelected ? .white : Color("ui/text"))
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 8)
        .frame(height: Self.paneRowHeight)
        .background(
            isSelected ? Color.accentColor : (isLifted ? Color("ui/surface-raised") : Color.clear),
            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
        )
        .contentShape(Rectangle())
        .scaleEffect(isLifted ? 1.03 : 1)
        .shadow(color: .black.opacity(isLifted ? 0.28 : 0), radius: isLifted ? 6 : 0, y: isLifted ? 3 : 0)
        .offset(y: offset)
        .zIndex(isLifted ? 1 : 0)
        // The dragged row follows the pointer directly; the rows making room for it slide.
        .animation(isLifted ? nil : .snappy(duration: 0.18), value: offset)
        .animation(.snappy(duration: 0.15), value: isLifted)
        .pointerStyle(isLifted ? .grabActive : .grabIdle)
        .gesture(paneRowGesture(pane, index: index))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { viewModel.selectPane(pane.id) }
        .accessibilityAction(named: "前面へ移動") { viewModel.reorderPane(id: pane.id, to: index + 1) }
        .accessibilityAction(named: "背面へ移動") { viewModel.reorderPane(id: pane.id, to: index - 1) }
    }

    private func paneRowGesture(_ pane: Pane, index: Int) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.paneListSpace))
            .onChanged { value in
                if paneDrag?.id != pane.id {
                    paneDrag = PaneListDrag(id: pane.id, startIndex: index)
                    viewModel.selectPane(pane.id)
                }
                guard var drag = paneDrag else { return }
                if abs(value.translation.height) > 3 {
                    drag.isMoving = true
                }
                // Keep the row inside the list: it can travel up to the first slot and down to the last.
                let pitch = Self.paneRowHeight + Self.paneRowSpacing
                let upper = -CGFloat(drag.startIndex) * pitch
                let lower = CGFloat(layout.panes.count - 1 - drag.startIndex) * pitch
                drag.translation = min(max(value.translation.height, upper), lower)
                paneDrag = drag
            }
            .onEnded { _ in
                guard let drag = paneDrag else { return }
                withAnimation(.snappy(duration: 0.2)) {
                    if drag.isMoving {
                        viewModel.reorderPane(id: drag.id, to: paneDropIndex(for: drag))
                    }
                    paneDrag = nil
                }
            }
    }

    private func paneDropIndex(for drag: PaneListDrag) -> Int {
        let steps = Int((drag.translation / (Self.paneRowHeight + Self.paneRowSpacing)).rounded())
        return min(max(drag.startIndex + steps, 0), layout.panes.count - 1)
    }

    /// The dragged row follows the pointer; the rows between its start and drop slots shift one
    /// slot towards the start to make room.
    private func paneRowOffset(index: Int, id: Pane.ID) -> CGFloat {
        guard let drag = paneDrag, drag.isMoving else { return 0 }
        if id == drag.id { return drag.translation }
        let pitch = Self.paneRowHeight + Self.paneRowSpacing
        let target = paneDropIndex(for: drag)
        if drag.startIndex < target, index > drag.startIndex, index <= target { return -pitch }
        if target < drag.startIndex, index >= target, index < drag.startIndex { return pitch }
        return 0
    }

    private var actionRow: some View {
        HStack(spacing: 8) {
            Button {
                viewModel.duplicateSelectedPane()
            } label: {
                Text("複製")
                    .font(.system(size: 12, weight: .medium))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Button(role: .destructive) {
                viewModel.deleteSelectedPane()
            } label: {
                Text("削除")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Color("ui/text-secondary"))
    }

    private var fieldBackground: Color {
        Color("ui/separator").opacity(0.25)
    }

    // MARK: - Metric Synchronization

    private func syncMetricStrings() {
        guard let frame = selectedPane?.frame else {
            xText = ""
            yText = ""
            wText = ""
            hText = ""
            return
        }
        xText = BrandTypography.formatValue(frame.x, unit: layout.unit, backingScale: backingScale)
        yText = BrandTypography.formatValue(frame.y, unit: layout.unit, backingScale: backingScale)
        wText = BrandTypography.formatValue(frame.width, unit: layout.unit, backingScale: backingScale)
        hText = BrandTypography.formatValue(frame.height, unit: layout.unit, backingScale: backingScale)
    }

    /// Applies the number typed into `field`. Anything that is not a number restores the current value.
    private func commitMetricField(_ field: MetricField) {
        guard var frame = selectedPane?.frame, field != .name else { return }
        guard let points = typedPoints(field) else {
            syncMetricStrings()
            return
        }
        frame[metric: field] = points.rounded()
        viewModel.updateSelectedPaneFrame(frame)
        syncMetricStrings()
    }

    /// Adds `delta` points to `field`, starting from what is typed there (or the pane's value if that
    /// is not a number), and applies it at once. Steps are in points whichever unit is shown, because
    /// panes are kept in whole points: at 2× a step of 1 shows as 2 px.
    private func stepMetricField(_ field: MetricField, by delta: Double) {
        guard var frame = selectedPane?.frame, field != .name else { return }
        let current = typedPoints(field) ?? frame[metric: field]
        frame[metric: field] = (current + delta).rounded()
        viewModel.updateSelectedPaneFrame(frame)
        syncMetricStrings()
    }

    /// The number typed into `field`, converted to points; nil if it is not a number.
    private func typedPoints(_ field: MetricField) -> Double? {
        let rawText: String
        switch field {
        case .name: return nil
        case .x: rawText = xText
        case .y: rawText = yText
        case .width: rawText = wText
        case .height: rawText = hText
        }
        guard let value = Double(rawText.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return nil
        }
        return layout.unit == .pt ? value : Units.points(fromPixels: value, scale: backingScale)
    }
}

private extension PaneRect {
    /// The value an inspector field edits. The name field has none.
    subscript(metric field: EditorInspectorView.MetricField) -> Double {
        get {
            switch field {
            case .name: 0
            case .x: x
            case .y: y
            case .width: width
            case .height: height
            }
        }
        set {
            switch field {
            case .name: break
            case .x: x = newValue
            case .y: y = newValue
            case .width: width = newValue
            case .height: height = newValue
            }
        }
    }
}

/// A row being pressed or dragged in the inspector's 枠 list.
private struct PaneListDrag: Equatable {
    let id: Pane.ID
    let startIndex: Int
    var translation: CGFloat = 0
    var isMoving = false
}

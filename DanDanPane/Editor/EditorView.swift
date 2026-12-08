import AppKit
import PaneGeometry
import PaneModel
import SwiftUI

/// Full-screen layout editor view.
struct EditorView: View {
    let viewModel: EditorViewModel
    let onCancel: () -> Void
    let onSave: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    @State private var dragStartFrame: PaneRect?
    @State private var resizeStartFrame: PaneRect?
    @State private var drawAnchor: CGPoint?
    @State private var drawPreview: PaneRect?
    @State private var inspectorOffset: CGSize = .zero
    @State private var inspectorDragBase: CGSize = .zero

    private var layout: PaneLayout { viewModel.session.workingLayout }
    private var screenSize: PaneSize { viewModel.session.displaySize }
    private var backingScale: Double { viewModel.backingScale }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Scrim + empty-canvas drag-to-draw
            Color.black.opacity(colorScheme == .dark ? 0.42 : 0.34)
                .contentShape(Rectangle())
                .gesture(canvasDrawGesture)
                .onTapGesture {
                    viewModel.selectPane(nil)
                }

            EditorGridView(gridSize: layout.grid.size, screenSize: screenSize)

            // Top and left rulers, below the panes so a pane at the screen edge is never hidden
            EditorRulersView(
                screenSize: screenSize,
                selectedFrame: viewModel.session.selectedPane?.frame,
                unit: layout.unit,
                backingScale: backingScale
            )

            // Editable panes
            ForEach(Array(layout.panes.enumerated()), id: \.element.id) { index, pane in
                EditablePaneView(
                    number: index + 1,
                    pane: pane,
                    isSelected: pane.id == viewModel.session.selectedPaneID,
                    isDimmed: viewModel.session.selectedPaneID != nil && pane.id != viewModel.session.selectedPaneID,
                    unit: layout.unit,
                    backingScale: backingScale
                )
                .frame(width: pane.frame.width, height: pane.frame.height)
                .offset(x: pane.frame.x, y: pane.frame.y)
                .gesture(moveGesture(for: pane))
                .onTapGesture {
                    viewModel.selectPane(pane.id)
                }
            }

            // Live drag-to-draw preview rectangle
            if let preview = drawPreview, preview.width > 0, preview.height > 0 {
                let nextColor = Color(paneColor: PaneColor.forIndex(layout.panes.count))
                RoundedRectangle(cornerRadius: PaneColor.cornerRadius, style: .continuous)
                    .fill(nextColor.opacity(PaneColor.fillOpacity))
                    .overlay {
                        RoundedRectangle(cornerRadius: PaneColor.cornerRadius, style: .continuous)
                            .strokeBorder(
                                nextColor,
                                style: StrokeStyle(lineWidth: 2, dash: [6, 4])
                            )
                    }
                    .frame(width: preview.width, height: preview.height)
                    .offset(x: preview.x, y: preview.y)
                    .allowsHitTesting(false)
            }

            // Empty layout prompt
            if layout.panes.isEmpty && drawPreview == nil {
                EmptyLayoutPrompt {
                    viewModel.addDefaultPane()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            // Selected pane border, 8 resize handles, and ruler distance guides
            if let selected = viewModel.session.selectedPane {
                DistanceGuidesView(
                    frame: selected.frame,
                    unit: layout.unit,
                    backingScale: backingScale
                )

                SelectionChromeView(
                    pane: selected,
                    onBeginResize: { _ in
                        if resizeStartFrame == nil {
                            resizeStartFrame = selected.frame
                        }
                    },
                    onResize: { handle, translation in
                        let initial = resizeStartFrame ?? selected.frame
                        viewModel.resizePane(
                            id: selected.id,
                            from: initial,
                            handle: handle,
                            translation: translation
                        )
                    },
                    onEndResize: {
                        resizeStartFrame = nil
                    }
                )
            }

            // Scaled layout notice banner
            if viewModel.session.isScaled {
                Text("画面サイズに合わせて比率で調整中（保存すると現在の画面サイズで記録されます）")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color("color/ink").opacity(0.88), in: Capsule())
                    .frame(maxWidth: .infinity, alignment: .top)
                    .padding(.top, EditorRulersView.thickness + 12)
                    .allowsHitTesting(false)
            }

            // Floating bottom toolbar
            EditorToolbarView(
                layout: layout,
                layoutNumber: viewModel.layoutNumber,
                backingScale: backingScale,
                onAddPane: { viewModel.addDefaultPane() },
                onChangeLayoutName: { viewModel.updateLayoutName($0) },
                onChangeGridSize: { viewModel.setGridSize($0) },
                onChangeUnit: { viewModel.setUnit($0) },
                onCancel: onCancel,
                onSave: onSave
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, 24)

            // Floating right-side inspector, topmost (draggable so it never blocks panes underneath)
            EditorInspectorView(
                viewModel: viewModel,
                backingScale: backingScale,
                onDragInspector: { translation in
                    inspectorOffset = CGSize(
                        width: inspectorDragBase.width + translation.width,
                        height: inspectorDragBase.height + translation.height
                    )
                },
                onEndDragInspector: {
                    inspectorDragBase = inspectorOffset
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .padding(.top, 96)
            .padding(.trailing, 24)
            .offset(inspectorOffset)
        }
        .coordinateSpace(name: "editorCanvas")
        .frame(width: screenSize.width, height: screenSize.height)
        .ignoresSafeArea()
    }

    // MARK: - Gestures

    private func moveGesture(for pane: Pane) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .named("editorCanvas"))
            .onChanged { value in
                if dragStartFrame == nil {
                    viewModel.selectPane(pane.id)
                    dragStartFrame = pane.frame
                }
                guard let initial = dragStartFrame else { return }
                viewModel.movePane(id: pane.id, from: initial, translation: value.translation)
            }
            .onEnded { _ in
                dragStartFrame = nil
            }
    }

    private var canvasDrawGesture: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .named("editorCanvas"))
            .onChanged { value in
                if drawAnchor == nil {
                    drawAnchor = value.startLocation
                }
                guard let anchor = drawAnchor else { return }
                drawPreview = viewModel.previewDrawnPane(from: anchor, to: value.location)
            }
            .onEnded { value in
                if let anchor = drawAnchor {
                    let rect = viewModel.previewDrawnPane(from: anchor, to: value.location)
                    if rect.width >= 40 && rect.height >= 40 {
                        viewModel.addPane(frame: rect)
                    }
                }
                drawAnchor = nil
                drawPreview = nil
            }
    }
}

/// One pane inside the editor: five-color fill/stroke, top-left badge, bottom-left geometry pill.
private struct EditablePaneView: View {
    let number: Int
    let pane: Pane
    let isSelected: Bool
    /// Another pane is selected: this one's fill and outline step back a little so the
    /// selected pane stands out. Labels keep full strength so they stay readable.
    let isDimmed: Bool
    let unit: LengthUnit
    let backingScale: Double

    var body: some View {
        let color = Color(paneColor: pane.color)
        let shape = RoundedRectangle(cornerRadius: PaneColor.cornerRadius, style: .continuous)

        shape
            .fill(color.opacity(PaneColor.fillOpacity * (isDimmed ? 0.6 : 1)))
            .overlay {
                shape.strokeBorder(color.opacity(isDimmed ? 0.6 : 1), lineWidth: PaneColor.strokeWidth)
            }
            .animation(.easeOut(duration: 0.15), value: isDimmed)
            .overlay(alignment: .topLeading) {
                Text("\(number)  \(pane.name)")
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .foregroundStyle(pane.color.prefersDarkText ? Color("color/ink") : .white)
                    .padding(.horizontal, 8)
                    .frame(height: 20)
                    .background(color, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .padding(.leading, 24)
                    .padding(.top, 12)
            }
            .overlay(alignment: .bottomLeading) {
                GeometryBadge(
                    frame: pane.frame,
                    unit: unit,
                    backingScale: backingScale
                )
                .padding(.leading, 16)
                .padding(.bottom, 12)
            }
            .contentShape(Rectangle())
    }
}

/// Bottom-left `X Y W H pt/px` pill shown on every pane in edit mode.
private struct GeometryBadge: View {
    let frame: PaneRect
    let unit: LengthUnit
    let backingScale: Double

    var body: some View {
        HStack(spacing: 8) {
            metric("X", frame.x)
            metric("Y", frame.y)
            metric("W", frame.width)
            metric("H", frame.height)
            Text(unit.rawValue)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.65))
        }
        .padding(.horizontal, 8)
        .frame(height: 22)
        .background(Color("color/ink").opacity(0.86), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        .allowsHitTesting(false)
    }

    private func metric(_ label: String, _ points: Double) -> some View {
        HStack(spacing: 3) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.6))
            Text(BrandTypography.formatValue(points, unit: unit, backingScale: backingScale))
                .font(BrandTypography.numeral(size: 10, weight: .semibold))
                .foregroundStyle(.white)
        }
    }
}

/// Accent selection ring set just outside the pane + 8 draggable resize handles.
private struct SelectionChromeView: View {
    let pane: Pane
    let onBeginResize: (ResizeHandle) -> Void
    let onResize: (ResizeHandle, CGSize) -> Void
    let onEndResize: () -> Void

    @Environment(\.colorSchemeContrast) private var contrast

    /// Gap between the pane's own outline and the selection ring, so the ring never merges
    /// with the pane colour (white and blue panes included).
    private static let ringGap: CGFloat = 3

    var body: some View {
        let ringWidth: CGFloat = contrast == .increased ? 2.5 : 1.5
        let gap = Self.ringGap
        let ring = RoundedRectangle(cornerRadius: PaneColor.cornerRadius + gap, style: .continuous)

        ZStack(alignment: .topLeading) {
            // Accent ring outside the pane with a thin dark edge on both sides, so it keeps
            // at least 3:1 contrast against light panes, dark scrim and the desktop alike.
            ZStack {
                ring.stroke(Color.black.opacity(0.45), lineWidth: ringWidth + 2)
                ring.stroke(Color.accentColor, lineWidth: ringWidth)
            }
            .frame(width: pane.frame.width + gap * 2, height: pane.frame.height + gap * 2)
            .offset(x: pane.frame.x - gap, y: pane.frame.y - gap)
            .allowsHitTesting(false)

            ForEach(ResizeHandle.allCases, id: \.self) { handle in
                let px = pane.frame.x + pane.frame.width * handle.unitPoint.x
                let py = pane.frame.y + pane.frame.height * handle.unitPoint.y

                ZStack {
                    Color.clear
                        .frame(width: 20, height: 20)
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(Color.white)
                        .overlay {
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .strokeBorder(Color.accentColor, lineWidth: 1)
                        }
                        .frame(width: 8, height: 8)
                        .shadow(color: .black.opacity(0.3), radius: 1.5, y: 0.5)
                }
                .contentShape(Rectangle())
                .pointerStyle(.frameResize(position: handle.framePosition))
                // The editor is a borderless panel above the menu bar; set the AppKit cursor too, so
                // the resize pointer shows even when SwiftUI's pointer style does not reach it.
                .onContinuousHover { phase in
                    switch phase {
                    case .active:
                        handle.resizeCursor.set()
                    case .ended:
                        NSCursor.arrow.set()
                    }
                }
                .position(x: px, y: py)
                .gesture(
                    DragGesture(minimumDistance: 1, coordinateSpace: .named("editorCanvas"))
                        .onChanged { value in
                            onBeginResize(handle)
                            onResize(handle, value.translation)
                        }
                        .onEnded { _ in
                            onEndResize()
                        }
                )
            }
        }
    }
}

extension ResizeHandle {
    /// The same native resize pointer as `framePosition`, as an AppKit cursor.
    var resizeCursor: NSCursor {
        let position: NSCursor.FrameResizePosition = switch self {
        case .topLeft: .topLeft
        case .top: .top
        case .topRight: .topRight
        case .left: .left
        case .right: .right
        case .bottomLeft: .bottomLeft
        case .bottom: .bottom
        case .bottomRight: .bottomRight
        }
        return NSCursor.frameResize(position: position, directions: .all)
    }

    /// The edge or corner for the native macOS resize pointer (↕ ↔ ⤡ ⤢).
    var framePosition: FrameResizePosition {
        switch self {
        case .topLeft: .topLeading
        case .top: .top
        case .topRight: .topTrailing
        case .left: .leading
        case .right: .trailing
        case .bottomLeft: .bottomLeading
        case .bottom: .bottom
        case .bottomRight: .bottomTrailing
        }
    }
}

/// Centered prompt shown when editing a brand-new empty layout.
private struct EmptyLayoutPrompt: View {
    let onAddPane: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Button(action: onAddPane) {
                Image(systemName: "plus")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 64, height: 64)
                    .background(Color.accentColor, in: Circle())
                    .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("枠を追加")

            Text("クリックで枠を追加　・　ドラッグで描く")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .frame(height: 25)
                .background(Color("color/ink").opacity(0.92), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
    }
}

import PaneGeometry
import PaneModel
import SwiftUI

/// The ⇧-drag snap overlay: subtle scrim, panes, hovered-pane highlight, and HUD.
/// Coordinates are pane space: points from the top-left of the display.
struct OverlayView: View {
    let state: OverlayState

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.12)

            if let layout = state.layout {
                ForEach(Array(state.panes.enumerated()), id: \.element.id) { index, pane in
                    PaneView(
                        number: index + 1,
                        pane: pane,
                        isHighlighted: pane.id == state.highlightedPaneID
                    )
                    .frame(width: pane.frame.width, height: pane.frame.height)
                    .offset(x: pane.frame.x, y: pane.frame.y)
                }

                OverlayHUD(
                    number: state.layoutNumber,
                    layout: layout
                )
                .frame(maxWidth: .infinity, alignment: .top)
                .padding(.top, 44)
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

/// One pane: 22% fill, 2 pt stroke, number and name badge at the top-left.
struct PaneView: View {
    let number: Int
    let pane: Pane
    let isHighlighted: Bool

    var body: some View {
        let color = Color(paneColor: pane.color)
        let shape = RoundedRectangle(cornerRadius: PaneColor.cornerRadius, style: .continuous)

        shape
            .fill(color.opacity(isHighlighted ? 0.5 : PaneColor.fillOpacity))
            .overlay {
                shape.strokeBorder(color, lineWidth: isHighlighted ? 4 : PaneColor.strokeWidth)
            }
            .overlay(alignment: .topLeading) {
                Text("\(number)  \(pane.name)")
                    .font(BrandTypography.numeral(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .foregroundStyle(pane.color.prefersDarkText ? Color("color/ink") : .white)
                    .padding(.horizontal, 8)
                    .frame(height: 20)
                    .background(color, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .padding(.leading, 24)
                    .padding(.top, 12)
            }
            .animation(.easeOut(duration: 0.12), value: isHighlighted)
    }
}

/// The capsule at the top: layout thumbnail, number and name, hint.
struct OverlayHUD: View {
    let number: Int
    let layout: PaneLayout

    var body: some View {
        HStack(spacing: 12) {
            LayoutThumbnail(layout: layout)
                .frame(width: 32, height: 20)
            HStack(spacing: 8) {
                Text("\(number)")
                    .font(BrandTypography.numeral(size: 12, weight: .semibold))
                Text(layout.name)
                    .font(.system(size: 12, weight: .semibold))
            }
            Divider()
                .frame(height: 16)
                .overlay(Color.white.opacity(0.3))
            Text("枠の上で離して配置（⇧ を離すとキャンセル）")
                .font(.system(size: 12))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .frame(height: 40)
        .background(Color("color/ink").opacity(0.92), in: Capsule())
        .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
    }
}

/// A miniature of the layout's panes.
struct LayoutThumbnail: View {
    let layout: PaneLayout

    var body: some View {
        GeometryReader { proxy in
            let bounds = Self.bounds(of: layout)
            let scale = min(
                proxy.size.width / max(bounds.width, 1),
                proxy.size.height / max(bounds.height, 1)
            )
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(Color.white.opacity(0.9))
                ForEach(layout.panes) { pane in
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(Color(paneColor: pane.color))
                        .overlay {
                            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                .strokeBorder(Color.black.opacity(0.25), lineWidth: 0.5)
                        }
                        .frame(width: pane.frame.width * scale, height: pane.frame.height * scale)
                        .offset(
                            x: (pane.frame.x - bounds.minX) * scale,
                            y: (pane.frame.y - bounds.minY) * scale
                        )
                }
            }
        }
    }

    private static func bounds(of layout: PaneLayout) -> CGRect {
        if layout.referenceSize.isValid {
            return CGRect(x: 0, y: 0, width: layout.referenceSize.width, height: layout.referenceSize.height)
        }
        return layout.panes.reduce(CGRect.null) { result, pane in
            result.union(CGRect(x: pane.frame.x, y: pane.frame.y, width: pane.frame.width, height: pane.frame.height))
        }
    }
}

extension Color {
    init(paneColor: PaneColor) {
        let hex = paneColor.hex
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

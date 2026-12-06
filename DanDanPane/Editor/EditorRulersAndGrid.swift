import PaneGeometry
import PaneModel
import SwiftUI

/// Background grid with fine lines (`gridSize`) and major lines (`gridSize * 5`), origin at `(0, 0)`.
struct EditorGridView: View {
    let gridSize: Double
    let screenSize: PaneSize

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            let step = max(gridSize, 1)
            let majorStep = step * 5
            var finePath = Path()
            var majorPath = Path()

            var x = step
            while x < size.width {
                let isMajor = abs(x.truncatingRemainder(dividingBy: majorStep)) < 0.001
                if isMajor {
                    majorPath.move(to: CGPoint(x: x, y: 0))
                    majorPath.addLine(to: CGPoint(x: x, y: size.height))
                } else {
                    finePath.move(to: CGPoint(x: x, y: 0))
                    finePath.addLine(to: CGPoint(x: x, y: size.height))
                }
                x += step
            }

            var y = step
            while y < size.height {
                let isMajor = abs(y.truncatingRemainder(dividingBy: majorStep)) < 0.001
                if isMajor {
                    majorPath.move(to: CGPoint(x: 0, y: y))
                    majorPath.addLine(to: CGPoint(x: size.width, y: y))
                } else {
                    finePath.move(to: CGPoint(x: 0, y: y))
                    finePath.addLine(to: CGPoint(x: size.width, y: y))
                }
                y += step
            }

            // Kept faint so the panes stay the focus; major lines remain readable as guides.
            let fineOpacity = colorScheme == .dark ? 0.04 : 0.05
            let majorOpacity = colorScheme == .dark ? 0.10 : 0.12
            context.stroke(finePath, with: .color(.white.opacity(fineOpacity)), lineWidth: 1)
            context.stroke(majorPath, with: .color(.white.opacity(majorOpacity)), lineWidth: 1)
        }
        .frame(width: screenSize.width, height: screenSize.height)
        .allowsHitTesting(false)
    }
}

/// Top and left rulers with selected-pane range highlights and pt/px tick labels.
struct EditorRulersView: View {
    static let thickness: CGFloat = 20

    let screenSize: PaneSize
    let selectedFrame: PaneRect?
    let unit: LengthUnit
    let backingScale: Double

    @Environment(\.colorScheme) private var colorScheme

    /// Neutral grey, no brand tint: the rulers are a measuring aid and should not compete with the panes.
    private var rulerBackground: Color {
        colorScheme == .dark
            ? Color(white: 0.12).opacity(0.92)
            : Color(white: 0.97).opacity(0.92)
    }

    /// The selected pane's span on the rulers, in neutral ink. The guide pills keep the accent colour.
    private var highlight: Color {
        Color("ui/text").opacity(colorScheme == .dark ? 0.16 : 0.10)
    }

    private var tickColor: Color {
        Color("ui/text-secondary").opacity(0.55)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Top ruler
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(rulerBackground)
                    .frame(width: screenSize.width, height: Self.thickness)
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(Color("ui/separator"))
                            .frame(height: 1)
                    }

                if let frame = selectedFrame {
                    Rectangle()
                        .fill(highlight)
                        .frame(width: frame.width, height: Self.thickness)
                        .offset(x: frame.x, y: 0)
                }

                Canvas { context, size in
                    var path = Path()
                    var x: Double = 20
                    while x < size.width {
                        let isMajor = Int(x) % 100 == 0
                        let tickHeight: CGFloat = isMajor ? 8 : 4
                        path.move(to: CGPoint(x: x + 0.5, y: size.height))
                        path.addLine(to: CGPoint(x: x + 0.5, y: size.height - tickHeight))
                        x += 20
                    }
                    context.stroke(path, with: .color(tickColor), lineWidth: 1)
                }
                .frame(width: screenSize.width, height: Self.thickness)

                ForEach(majorMarks(limit: screenSize.width), id: \.self) { mark in
                    Text(BrandTypography.formatValue(mark, unit: unit, backingScale: backingScale))
                        .font(BrandTypography.numeral(size: 9, weight: .medium))
                        .foregroundStyle(Color("ui/text-secondary"))
                        .offset(x: mark + 3, y: 2)
                }
            }

            // Left ruler
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(rulerBackground)
                    .frame(width: Self.thickness, height: screenSize.height)
                    .overlay(alignment: .trailing) {
                        Rectangle()
                            .fill(Color("ui/separator"))
                            .frame(width: 1)
                    }

                if let frame = selectedFrame {
                    Rectangle()
                        .fill(highlight)
                        .frame(width: Self.thickness, height: frame.height)
                        .offset(x: 0, y: frame.y)
                }

                Canvas { context, size in
                    var path = Path()
                    var y: Double = 20
                    while y < size.height {
                        let isMajor = Int(y) % 100 == 0
                        let tickWidth: CGFloat = isMajor ? 8 : 4
                        path.move(to: CGPoint(x: size.width, y: y + 0.5))
                        path.addLine(to: CGPoint(x: size.width - tickWidth, y: y + 0.5))
                        y += 20
                    }
                    context.stroke(path, with: .color(tickColor), lineWidth: 1)
                }
                .frame(width: Self.thickness, height: screenSize.height)

                ForEach(majorMarks(limit: screenSize.height), id: \.self) { mark in
                    Text(BrandTypography.formatValue(mark, unit: unit, backingScale: backingScale))
                        .font(BrandTypography.numeral(size: 9, weight: .medium))
                        .foregroundStyle(Color("ui/text-secondary"))
                        .rotationEffect(.degrees(-90))
                        .fixedSize()
                        .frame(width: Self.thickness, height: 24, alignment: .center)
                        .offset(x: -1, y: mark + 2)
                }
            }

            // Top-left corner unit badge
            ZStack {
                Rectangle()
                    .fill(rulerBackground)
                Text(unit.rawValue)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color("ui/text-secondary"))
            }
            .frame(width: Self.thickness, height: Self.thickness)
            .overlay(alignment: .trailing) {
                Rectangle().fill(Color("ui/separator")).frame(width: 1)
            }
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color("ui/separator")).frame(height: 1)
            }
        }
        .allowsHitTesting(false)
    }

    private func majorMarks(limit: Double) -> [Double] {
        var result: [Double] = []
        var value = 100.0
        while value < limit - 20 {
            result.append(value)
            value += 100
        }
        return result
    }
}

/// Dashed accent guides and distance pills from the selected pane to the top and left rulers.
struct DistanceGuidesView: View {
    let frame: PaneRect
    let unit: LengthUnit
    let backingScale: Double

    private let ruler = Double(EditorRulersView.thickness)

    var body: some View {
        ZStack(alignment: .topLeading) {
            if frame.x > ruler + 4 {
                let midY = frame.y + frame.height / 2
                Path { path in
                    path.move(to: CGPoint(x: ruler, y: midY))
                    path.addLine(to: CGPoint(x: frame.x, y: midY))
                }
                .stroke(
                    Color.accentColor,
                    style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                )

                GuidePill(text: BrandTypography.formatValue(frame.x, unit: unit, backingScale: backingScale))
                    .position(x: (ruler + frame.x) / 2, y: midY)
            }

            if frame.y > ruler + 4 {
                let midX = frame.x + frame.width / 2
                Path { path in
                    path.move(to: CGPoint(x: midX, y: ruler))
                    path.addLine(to: CGPoint(x: midX, y: frame.y))
                }
                .stroke(
                    Color.accentColor,
                    style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                )

                GuidePill(text: BrandTypography.formatValue(frame.y, unit: unit, backingScale: backingScale))
                    .position(x: midX, y: (ruler + frame.y) / 2)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct GuidePill: View {
    let text: String

    var body: some View {
        Text(text)
            .font(BrandTypography.numeral(size: 10, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

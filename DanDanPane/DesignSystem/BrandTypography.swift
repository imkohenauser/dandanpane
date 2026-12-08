import PaneGeometry
import PaneModel
import SwiftUI

/// Centralized numeric typography so custom numerals can replace system monospaced digits
/// in a single place.
enum BrandTypography {
    static func numeral(size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight).monospacedDigit()
    }

    /// Formats a point measurement in `unit` (`pt` or `px`) as an integer string.
    static func formatValue(_ points: Double, unit: LengthUnit, backingScale: Double) -> String {
        switch unit {
        case .pt:
            "\(Int(points.rounded()))"
        case .px:
            "\(Int(Units.pixels(fromPoints: points, scale: backingScale).rounded()))"
        }
    }

    /// The companion unit displayed alongside the primary unit in the inspector.
    static func secondaryUnit(for unit: LengthUnit) -> LengthUnit {
        unit == .pt ? .px : .pt
    }
}

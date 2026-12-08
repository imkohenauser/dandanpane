/// The five pane colours (五色) used by DanDanPane.
///
/// New panes take colours in this order; the sixth and later start again from blue.
/// Light and dark appearances share the same five, because legibility depends on
/// the wallpaper rather than the system appearance.
public enum PaneColor: String, Codable, CaseIterable, Sendable {
    case blue    // 群青
    case yellow  // 石黄
    case red     // 朱
    case white   // 胡粉
    case black   // 墨

    /// sRGB hex value, e.g. `0x1E3466`.
    public var hex: UInt32 {
        switch self {
        case .blue: 0x1E3466
        case .yellow: 0xDDA52E
        case .red: 0xC7372F
        case .white: 0xF5F5F5
        case .black: 0x1A1A1A
        }
    }

    /// Short Japanese name shown in the inspector and as a new pane's default name.
    public var displayName: String {
        switch self {
        case .blue: "青"
        case .yellow: "黄"
        case .red: "赤"
        case .white: "白"
        case .black: "黒"
        }
    }

    /// Light colours need dark text on their badge.
    public var prefersDarkText: Bool {
        self == .yellow || self == .white
    }

    /// Fill opacity of a pane on the overlay.
    public static let fillOpacity = 0.22
    /// Stroke width of a pane on the overlay, in points. Kept to a single point so panes read
    /// as light outlines rather than heavy frames.
    public static let strokeWidth = 1.0
    /// Corner radius of a pane, in points. Matches a standard macOS 26 window (16 pt), so a
    /// pane reads as the window that will fill it.
    public static let cornerRadius = 16.0

    /// Colour for the pane at `index` (0-based) in a layout.
    public static func forIndex(_ index: Int) -> PaneColor {
        let all = allCases
        return all[((index % all.count) + all.count) % all.count]
    }
}

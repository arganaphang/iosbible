import SwiftUI

extension HighlightColor {
    var name: LocalizedStringKey {
        switch self {
        case .yellow: "Yellow"
        case .green: "Green"
        case .blue: "Blue"
        case .pink: "Pink"
        case .orange: "Orange"
        }
    }

    /// The swatch shown in pickers.
    var swatch: Color {
        switch self {
        case .yellow: Color(red: 1.0, green: 0.85, blue: 0.25)
        case .green: Color(red: 0.45, green: 0.85, blue: 0.45)
        case .blue: Color(red: 0.45, green: 0.70, blue: 1.0)
        case .pink: Color(red: 1.0, green: 0.55, blue: 0.75)
        case .orange: Color(red: 1.0, green: 0.65, blue: 0.30)
        }
    }

    /// Background behind highlighted text; softer on dark themes to keep text readable.
    func background(dark: Bool) -> Color {
        swatch.opacity(dark ? 0.35 : 0.45)
    }
}

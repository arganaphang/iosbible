import SwiftUI
import UIKit

/// Colour scheme for the reading surface.
enum ReaderTheme: String, CaseIterable, Identifiable {
    case system, light, sepia, gray, dark

    var id: String { rawValue }

    var name: LocalizedStringKey {
        switch self {
        case .system: "Automatic"
        case .light: "Light"
        case .sepia: "Sepia"
        case .gray: "Gray"
        case .dark: "Dark"
        }
    }

    /// nil follows the system setting.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light, .sepia: .light
        case .gray, .dark: .dark
        }
    }

    var background: Color {
        switch self {
        case .system: Color(uiColor: .systemBackground)
        case .light: .white
        case .sepia: Color(red: 0.98, green: 0.95, blue: 0.88)
        case .gray: Color(red: 0.20, green: 0.21, blue: 0.22)
        case .dark: .black
        }
    }

    var text: Color {
        switch self {
        case .system: Color(uiColor: .label)
        case .light: Color(white: 0.08)
        case .sepia: Color(red: 0.27, green: 0.20, blue: 0.13)
        case .gray: Color(white: 0.90)
        case .dark: Color(white: 0.88)
        }
    }

    var secondaryText: Color {
        switch self {
        case .system: Color(uiColor: .secondaryLabel)
        case .light: Color(white: 0.45)
        case .sepia: Color(red: 0.55, green: 0.45, blue: 0.34)
        case .gray: Color(white: 0.62)
        case .dark: Color(white: 0.55)
        }
    }

    /// Words of Jesus.
    var redLetter: Color {
        switch self {
        case .system: Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
            ? UIColor(red: 1.0, green: 0.45, blue: 0.42, alpha: 1)
            : UIColor(red: 0.72, green: 0.11, blue: 0.11, alpha: 1) })
        case .light: Color(red: 0.72, green: 0.11, blue: 0.11)
        case .sepia: Color(red: 0.66, green: 0.13, blue: 0.08)
        case .gray, .dark: Color(red: 1.0, green: 0.45, blue: 0.42)
        }
    }

    var isDark: Bool {
        switch self {
        case .system: false
        case .light, .sepia: false
        case .gray, .dark: true
        }
    }
}

/// Reading typefaces; all ship with iOS.
enum ReaderFont: String, CaseIterable, Identifiable {
    case newYork, sanFrancisco, georgia, palatino, charter, iowan, baskerville, avenir

    var id: String { rawValue }

    var name: String {
        switch self {
        case .newYork: "New York"
        case .sanFrancisco: "San Francisco"
        case .georgia: "Georgia"
        case .palatino: "Palatino"
        case .charter: "Charter"
        case .iowan: "Iowan Old Style"
        case .baskerville: "Baskerville"
        case .avenir: "Avenir Next"
        }
    }

    func font(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        switch self {
        case .newYork: .system(size: size, weight: weight, design: .serif)
        case .sanFrancisco: .system(size: size, weight: weight)
        case .georgia: .custom("Georgia", fixedSize: size).weight(weight)
        case .palatino: .custom("Palatino", fixedSize: size).weight(weight)
        case .charter: .custom("Charter", fixedSize: size).weight(weight)
        case .iowan: .custom("Iowan Old Style", fixedSize: size).weight(weight)
        case .baskerville: .custom("Baskerville", fixedSize: size).weight(weight)
        case .avenir: .custom("Avenir Next", fixedSize: size).weight(weight)
        }
    }
}

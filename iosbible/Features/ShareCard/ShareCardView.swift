import SwiftUI

/// The story image: verse centred in a serif face, a short rule, and the reference in spaced capitals.
/// Laid out at 360 × 640 points and rendered at 3× for a 1080 × 1920 image. Content stays inside the
/// middle of the card, clear of the areas Instagram covers with its own controls.
struct ShareCardView: View {
    static let size = CGSize(width: 360, height: 640)

    let content: ShareCardContent
    let style: ShareCardStyle

    var body: some View {
        ZStack {
            Rectangle().fill(style.background)
            VStack(spacing: 0) {
                Text(body(size: content.fontSize))
                    .font(.system(size: content.fontSize, weight: .regular, design: .serif))
                    .lineSpacing(content.fontSize * 0.32)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(style.ink)
                    .minimumScaleFactor(0.6)

                Rectangle()
                    .fill(style.ink.opacity(0.35))
                    .frame(width: 28, height: 1)
                    .padding(.top, 26)
                    .padding(.bottom, 18)

                Text(content.reference.uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(2.4)
                    .foregroundStyle(style.ink.opacity(0.85))
                if !content.versionName.isEmpty {
                    Text(content.versionName.uppercased())
                        .font(.system(size: 9, weight: .medium))
                        .tracking(2)
                        .foregroundStyle(style.ink.opacity(0.5))
                        .padding(.top, 6)
                }
            }
            .padding(.horizontal, 44)
            .padding(.vertical, 120)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.colorScheme, .light)
    }

    /// The verses with small, light verse numbers when there are several.
    private func body(size: Double) -> AttributedString {
        var out = AttributedString()
        for (index, verse) in content.verses.enumerated() {
            if index > 0 { out += AttributedString(" ") }
            // A narrow no-break space keeps each number on the same line as its verse.
            if content.showsVerseNumbers {
                var number = AttributedString("\(verse.number)\u{202F}")
                number.font = .system(size: size * 0.55, weight: .medium, design: .serif)
                number.baselineOffset = size * 0.3
                number.foregroundColor = style.ink.opacity(0.45)
                out += number
            }
            out += AttributedString(verse.text)
        }
        return out
    }
}

extension ShareCardStyle {
    var name: LocalizedStringKey {
        switch self {
        case .paper: "Paper"
        case .night: "Night"
        case .sage: "Sage"
        case .dusk: "Dusk"
        }
    }

    var ink: Color {
        switch self {
        case .paper: Color(red: 0.17, green: 0.15, blue: 0.13)
        case .night: Color(red: 0.93, green: 0.91, blue: 0.87)
        case .sage: Color(red: 0.14, green: 0.19, blue: 0.16)
        case .dusk: Color(red: 0.98, green: 0.96, blue: 0.94)
        }
    }

    var background: AnyShapeStyle {
        switch self {
        case .paper: AnyShapeStyle(Color(red: 0.97, green: 0.95, blue: 0.92))
        case .night: AnyShapeStyle(Color(red: 0.07, green: 0.07, blue: 0.08))
        case .sage: AnyShapeStyle(Color(red: 0.86, green: 0.90, blue: 0.85))
        case .dusk: AnyShapeStyle(LinearGradient(
            colors: [Color(red: 0.20, green: 0.22, blue: 0.33), Color(red: 0.45, green: 0.38, blue: 0.50)],
            startPoint: .top, endPoint: .bottom
        ))
        }
    }

    /// A small sample for the style picker.
    var swatch: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(background)
            .overlay {
                Text("Aa")
                    .font(.system(size: 14, design: .serif))
                    .foregroundStyle(ink)
            }
    }
}

enum ShareCardRenderer {
    /// Renders the card as a 1080 × 1920 image.
    @MainActor
    static func image(_ content: ShareCardContent, style: ShareCardStyle) -> UIImage? {
        let renderer = ImageRenderer(content: ShareCardView(content: content, style: style))
        renderer.scale = 3
        return renderer.uiImage
    }
}

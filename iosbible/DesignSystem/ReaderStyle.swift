import SwiftUI

/// Everything the reading views need to draw text, derived from `ReaderSettings`.
struct ReaderStyle {
    var theme: ReaderTheme
    var font: ReaderFont
    var textSize: Double
    var lineSpacing: Double

    init(_ settings: ReaderSettings, textSize: Double? = nil) {
        theme = settings.theme
        font = settings.font
        self.textSize = textSize ?? settings.textSize
        lineSpacing = settings.lineSpacing
    }

    var lineGap: CGFloat { textSize * lineSpacing }

    func bodyFont(scale: Double = 1, weight: Font.Weight = .regular) -> Font {
        font.font(size: textSize * scale, weight: weight)
    }
}

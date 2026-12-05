import BibleKit
import SwiftUI

/// Builds styled text from formatter runs. Footnote and cross-reference marks become links
/// handled by `ChapterView`'s `openURL` action.
enum VerseText {
    static func attributed(
        _ paragraph: FormattedText.Paragraph,
        ari: Ari,
        number: Int?,
        style: ReaderStyle,
        highlight: HighlightColor? = nil
    ) -> AttributedString {
        var out = AttributedString()
        if let number {
            var n = AttributedString("\(number)\u{2009}")
            n.font = .system(size: style.textSize * 0.6, weight: .semibold)
            n.baselineOffset = style.textSize * 0.35
            n.foregroundColor = style.theme.secondaryText
            out += n
        }
        let marked = highlight?.background(dark: style.theme.isDark)
        for run in paragraph.runs {
            switch run {
            case .text(let s, let textStyle):
                var a = styled(s, textStyle, theme: style.theme)
                if let marked { a.backgroundColor = marked }
                out += a
            case .lineBreak:
                out += AttributedString("\n")
            case .footnote(let field):
                var mark = AttributedString(superscript(field))
                mark.link = NoteLink.url(.init(kind: .footnote, verse: ari, field: field))
                mark.foregroundColor = .accentColor
                out += mark
            case .xref(let field):
                var mark = AttributedString("\u{203B}")
                mark.link = NoteLink.url(.init(kind: .xref, verse: ari, field: field))
                mark.font = .system(size: style.textSize * 0.75)
                mark.baselineOffset = style.textSize * 0.25
                out += mark
            case .link(_, let label, let textStyle):
                out += styled(label, textStyle, theme: style.theme)
            }
        }
        return out
    }

    static func styled(_ s: String, _ style: FormattedText.TextStyle, theme: ReaderTheme) -> AttributedString {
        var a = AttributedString(s)
        if style.contains(.italic) { a.inlinePresentationIntent = .emphasized }
        if style.contains(.redLetter) { a.foregroundColor = theme.redLetter }
        return a
    }

    private static let superscriptDigits: [Character] = ["⁰", "¹", "²", "³", "⁴", "⁵", "⁶", "⁷", "⁸", "⁹"]

    static func superscript(_ n: Int) -> String {
        String(String(n).compactMap { $0.wholeNumberValue.map { superscriptDigits[$0] } })
    }
}

/// `biblenote://footnote/<arif>` and `biblenote://xref/<arif>` links inside verse text.
enum NoteLink {
    static func url(_ note: NoteReference) -> URL {
        URL(string: "biblenote://\(note.kind == .footnote ? "footnote" : "xref")/\(note.arif)")!
    }

    static func parse(_ url: URL) -> NoteReference? {
        guard url.scheme == "biblenote", let host = url.host(),
              let arif = Int(url.lastPathComponent) else { return nil }
        let kind: NoteReference.Kind
        switch host {
        case "footnote": kind = .footnote
        case "xref": kind = .xref
        default: return nil
        }
        return NoteReference(kind: kind, verse: Ari(rawValue: arif >> 8), field: arif & 0xFF)
    }
}

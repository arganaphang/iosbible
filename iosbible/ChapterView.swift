import BibleKit
import SwiftUI

struct ChapterView: View {
    @Environment(ReaderModel.self) private var model
    let bible: Bible
    let chapter: ChapterText
    let pericopes: [PericopeBlock]
    let style: ReaderStyle
    let marks: ChapterMarks
    @Binding var selection: Set<Int>
    let onNote: (NoteReference) -> Void
    let onSwipe: (_ forward: Bool) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(chapter.verses.enumerated()), id: \.offset) { index, text in
                        let verse = index + 1
                        ForEach(headings(before: verse), id: \.self) { block in
                            PericopeHeader(block: block, style: style)
                        }
                        VerseView(
                            ari: chapter.ari(verse: verse),
                            formatted: VerseFormatter.format(text),
                            style: style,
                            highlight: marks.highlights[verse],
                            isBookmarked: marks.bookmarks.contains(verse),
                            hasNote: marks.notes.contains(verse),
                            isSelected: selection.contains(verse)
                        )
                        .contentShape(.rect)
                        .onTapGesture { toggle(verse) }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAddTraits(selection.contains(verse) ? .isSelected : [])
                        .accessibilityHint("Selects the verse for bookmarking, highlighting or notes")
                        .id(verse)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .id(chapter.ari(verse: 0))
            .background(style.theme.background)
            .environment(\.openURL, OpenURLAction { url in
                guard let note = NoteLink.parse(url) else { return .systemAction }
                onNote(note)
                return .handled
            })
            .simultaneousGesture(
                DragGesture(minimumDistance: 30).onEnded { value in
                    let dx = value.translation.width, dy = value.translation.height
                    guard abs(dx) > 80, abs(dx) > abs(dy) * 2 else { return }
                    onSwipe(dx < 0)
                }
            )
            .onAppear { scroll(proxy) }
            .onChange(of: model.scrollTarget) { scroll(proxy) }
        }
    }

    private func toggle(_ verse: Int) {
        if selection.contains(verse) { selection.remove(verse) } else { selection.insert(verse) }
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        guard let verse = model.scrollTarget else { return }
        model.scrollTarget = nil
        Task { @MainActor in proxy.scrollTo(verse, anchor: .top) }
    }

    /// Headings placed before `verse`. Headings for verse 0 or past the end go with the nearest verse.
    private func headings(before verse: Int) -> [PericopeBlock] {
        pericopes.filter { block in
            let v = min(max(block.ari.verse, 1), chapter.verses.count)
            return v == verse
        }
    }
}

struct PericopeHeader: View {
    let block: PericopeBlock
    let style: ReaderStyle

    var body: some View {
        VStack(spacing: 2) {
            Text(block.title)
                .font(style.bodyFont(scale: 0.95, weight: .bold))
                .foregroundStyle(style.theme.text)
            if !block.parallels.isEmpty {
                Text(block.parallels.joined(separator: "; "))
                    .font(.system(size: style.textSize * 0.7))
                    .foregroundStyle(style.theme.secondaryText)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 18)
        .padding(.bottom, 6)
        .accessibilityAddTraits(.isHeader)
    }
}

struct VerseView: View {
    let ari: Ari
    let formatted: FormattedText
    let style: ReaderStyle
    var highlight: HighlightColor?
    var isBookmarked = false
    var hasNote = false
    var isSelected = false

    var body: some View {
        let paragraphs = formatted.paragraphs
        VStack(alignment: .leading, spacing: style.textSize * 0.3) {
            ForEach(Array(paragraphs.enumerated()), id: \.offset) { index, paragraph in
                let text = Text(VerseText.attributed(
                    paragraph, ari: ari, number: index == 0 ? ari.verse : nil, style: style, highlight: highlight
                ))
                Group {
                    if index == paragraphs.count - 1, isBookmarked || hasNote {
                        Text("\(text)\(indicators)")
                    } else {
                        text
                    }
                }
                .font(style.bodyFont())
                .foregroundStyle(style.theme.text)
                .lineSpacing(style.lineGap)
                .padding(.leading, indent(paragraph.style))
                .padding(.top, index > 0 && paragraph.style == .paragraphStart ? style.textSize * 0.4 : 0)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 2)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.accentColor.opacity(0.14))
                    .padding(.horizontal, -6)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if isSelected {
                Rectangle()
                    .fill(Color.accentColor)
                    .frame(height: 1.5)
                    .padding(.bottom, -1)
            }
        }
        .padding(.top, paragraphs.first?.style == .paragraphStart ? style.textSize * 0.5 : 0)
        .padding(.bottom, style.textSize * 0.25)
        .accessibilityElement(children: .combine)
        .accessibilityValue(accessibilityMarks)
    }

    private var indicators: Text {
        var t = Text("")
        if isBookmarked {
            t = Text("\(t) \(Image(systemName: "bookmark.fill"))")
        }
        if hasNote {
            t = Text("\(t) \(Image(systemName: "note.text"))")
        }
        return t.font(.system(size: style.textSize * 0.6)).foregroundStyle(Color.accentColor)
    }

    private var accessibilityMarks: String {
        var parts: [String] = []
        if highlight != nil { parts.append("Highlighted") }
        if isBookmarked { parts.append("Bookmarked") }
        if hasNote { parts.append("Has note") }
        if isSelected { parts.append("Selected") }
        return parts.joined(separator: ", ")
    }

    private func indent(_ style: FormattedText.ParagraphStyle) -> CGFloat {
        if case .indent(let level) = style, level > 0 { CGFloat(level) * self.style.textSize * 1.1 } else { 0 }
    }
}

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

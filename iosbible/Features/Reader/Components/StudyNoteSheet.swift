import BibleKit
import SwiftUI

/// Shows a footnote or cross-reference. Cross-reference targets open in the reader.
struct StudyNoteSheet: View {
    let bible: Bible
    let note: NoteReference
    let style: ReaderStyle
    let onOpen: (Ari) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let content {
                        let formatted = VerseFormatter.formatNote(content)
                        ForEach(Array(formatted.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                            Text(attributed(paragraph))
                                .font(style.bodyFont(scale: 0.9))
                                .foregroundStyle(style.theme.text)
                                .lineSpacing(style.lineGap)
                        }
                        if note.kind == .xref {
                            previews(formatted)
                        }
                    } else {
                        Text(note.kind == .footnote
                             ? String(localized: "This footnote is missing from the version file.")
                             : String(localized: "This cross-reference is missing from the version file."))
                            .foregroundStyle(style.theme.secondaryText)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(style.theme.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .environment(\.openURL, OpenURLAction { url in
                guard let target = TargetLink.ari(from: url) else { return .systemAction }
                onOpen(target)
                return .handled
            })
        }
    }

    private var title: String {
        let kind = note.kind == .footnote ? String(localized: "Footnote") : String(localized: "Cross-references")
        return "\(kind) · \(bible.reference(note.verse))"
    }

    private var content: String? {
        note.kind == .footnote ? bible.footnote(arif: note.arif) : bible.xref(arif: note.arif)
    }

    private func attributed(_ paragraph: FormattedText.Paragraph) -> AttributedString {
        var out = AttributedString()
        for run in paragraph.runs {
            switch run {
            case .text(let s, let textStyle): out += VerseText.styled(s, textStyle, theme: style.theme)
            case .lineBreak: out += AttributedString("\n")
            case .footnote, .xref: break
            case .link(let target, let label, let textStyle):
                var a = VerseText.styled(label, textStyle, theme: style.theme)
                if let url = TargetLink.url(target) { a.link = url }
                out += a
            }
        }
        return out
    }

    /// The text of each target verse, so the reader can see it without leaving.
    @ViewBuilder private func previews(_ formatted: FormattedText) -> some View {
        let targets = formatted.paragraphs.flatMap(\.runs).flatMap { run -> [AriRange] in
            if case .link(let target, _, _) = run { TargetDecoder.decode(target) } else { [] }
        }
        ForEach(Array(targets.prefix(20).enumerated()), id: \.offset) { _, range in
            Button { onOpen(range.start) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(bible.reference(range.start, through: range.end))
                        .font(.subheadline.weight(.semibold))
                    if let text = previewText(range) {
                        Text(text)
                            .font(style.bodyFont(scale: 0.85))
                            .foregroundStyle(style.theme.text)
                            .lineLimit(4)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
            }
            .buttonStyle(.plain)
        }
    }

    private func previewText(_ range: AriRange) -> String? {
        let start = range.start.verse == 0 ? Ari(book: range.start.book, chapter: range.start.chapter, verse: 1) : range.start
        guard let first = bible.verse(start) else { return nil }
        return VerseFormatter.plainText(first)
    }
}

/// `bibletarget:?t=o:Gen.2.1` links inside cross-reference text.
enum TargetLink {
    static func url(_ target: String) -> URL? {
        var c = URLComponents()
        c.scheme = "bibletarget"
        c.queryItems = [URLQueryItem(name: "t", value: target)]
        return c.url
    }

    static func ari(from url: URL) -> Ari? {
        guard url.scheme == "bibletarget",
              let target = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "t" })?.value
        else { return nil }
        return TargetDecoder.decode(target).first?.start
    }
}

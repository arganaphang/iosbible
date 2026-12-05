import Foundation

/// A verse (or footnote / cross-reference text) broken into UI-neutral paragraphs and runs.
public struct FormattedText: Hashable, Sendable {
    public var paragraphs: [Paragraph]

    /// True when the text opens with `@^` or `@1`–`@4`: the verse number belongs in a gutter
    /// beside the text rather than inline (upstream `VerseRenderer.renderVerseNumber`).
    public var numberInGutter: Bool

    public struct Paragraph: Hashable, Sendable {
        public var style: ParagraphStyle
        public var runs: [Run]
    }

    public enum ParagraphStyle: Hashable, Sendable {
        /// No paragraph marker: continues the flow of the previous verse.
        case continuation
        /// `@0`...`@4`: block indented by the given level (0 = flush, with hanging indent).
        case indent(Int)
        /// `@^`: a new prose paragraph (first-line indent).
        case paragraphStart
    }

    public enum Run: Hashable, Sendable {
        case text(String, TextStyle)
        /// `@8`: forced line break.
        case lineBreak
        /// Footnote marker for field N of this verse (`@<fN@>…@/`).
        case footnote(field: Int)
        /// Cross-reference marker for field N of this verse (`@<xN@>…@/`).
        case xref(field: Int)
        /// A target link inside cross-reference text (`@<to:Gen.2.1@>label@/`).
        /// `target` is in `TargetDecoder` form, e.g. `o:Gen.2.1`.
        case link(target: String, label: String, TextStyle)
    }

    public struct TextStyle: OptionSet, Hashable, Sendable {
        public let rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }
        /// `@6`…`@5`: words of Jesus.
        public static let redLetter = TextStyle(rawValue: 1)
        /// `@9`…`@7`
        public static let italic = TextStyle(rawValue: 2)
    }
}

/// Parses the `@` markup used in YES verse text.
///
/// Only verses starting with `@@` carry markup; anything else is plain text.
/// Markers: `@0`–`@4` indent, `@^` paragraph, `@6`/`@5` red letter, `@9`/`@7` italic,
/// `@8` line break, `@<tag@>text@/` special tag (`fN` footnote, `xN` xref, `t…` link target).
public enum VerseFormatter {
    /// Formats verse text. Plain verses become one `.continuation` paragraph.
    public static func format(_ verse: String) -> FormattedText {
        guard verse.hasPrefix("@@") else {
            return FormattedText(
                paragraphs: [.init(style: .continuation, runs: verse.isEmpty ? [] : [.text(verse, [])])],
                numberInGutter: false
            )
        }
        return parse(Substring(verse).dropFirst(2))
    }

    /// Formats footnote or cross-reference content, which carries markup without the `@@` prefix.
    public static func formatNote(_ text: String) -> FormattedText {
        parse(text.hasPrefix("@@") ? Substring(text).dropFirst(2) : Substring(text))
    }

    /// Strips all markup, keeping words readable (upstream `FormattedVerseText.removeSpecialCodes`).
    public static func plainText(_ text: String) -> String {
        guard text.hasPrefix("@") else { return text }
        var out = ""
        out.reserveCapacity(text.count)
        var i = text.startIndex
        while let at = text[i...].firstIndex(of: "@") {
            out += text[i ..< at]
            let marker = text.index(after: at)
            guard marker < text.endIndex else { i = text.endIndex; break }
            i = text.index(after: marker)
            switch text[marker] {
            case "<":
                if let close = text[i...].range(of: "@>") { i = close.upperBound }
            case "0", "1", "2", "3", "4", "^", "8":
                if let last = out.last, !last.isWhitespace { out += " " }
            default:
                break
            }
        }
        out += text[i...]
        return out
    }

    private static func parse(_ body: Substring) -> FormattedText {
        var paragraphs = [FormattedText.Paragraph(style: .continuation, runs: [])]
        var style: FormattedText.TextStyle = []
        var tag: String?         // set between @< and @/
        var tagText = ""         // text between @> and @/
        var inTagName = false    // between @< and @>
        let numberInGutter = body.hasPrefix("@^") || body.hasPrefix("@1") || body.hasPrefix("@2")
            || body.hasPrefix("@3") || body.hasPrefix("@4")

        func emit(_ s: Substring) {
            guard !s.isEmpty else { return }
            if tag != nil, !inTagName { tagText += s; return }
            if inTagName { tag! += s; return }
            if case .text(let prev, let prevStyle)? = paragraphs[paragraphs.count - 1].runs.last, prevStyle == style {
                paragraphs[paragraphs.count - 1].runs[paragraphs[paragraphs.count - 1].runs.count - 1] = .text(prev + s, style)
            } else {
                paragraphs[paragraphs.count - 1].runs.append(.text(String(s), style))
            }
        }

        func append(_ run: FormattedText.Run) { paragraphs[paragraphs.count - 1].runs.append(run) }

        var i = body.startIndex
        while i < body.endIndex {
            guard let at = body[i...].firstIndex(of: "@") else {
                emit(body[i...])
                break
            }
            emit(body[i ..< at])
            let marker = body.index(after: at)
            guard marker < body.endIndex else { break }
            i = body.index(after: marker)
            let c = body[marker]

            if inTagName, c != ">" { continue }

            switch c {
            case "0", "1", "2", "3", "4", "^":
                let newStyle: FormattedText.ParagraphStyle = c == "^" ? .paragraphStart : .indent(c.wholeNumberValue!)
                if paragraphs[paragraphs.count - 1].runs.isEmpty {
                    paragraphs[paragraphs.count - 1].style = newStyle
                } else {
                    paragraphs.append(.init(style: newStyle, runs: []))
                }
            case "6": style.insert(.redLetter)
            case "5": style.remove(.redLetter)
            case "9": style.insert(.italic)
            case "7": style.remove(.italic)
            case "8": append(.lineBreak)
            case "<":
                tag = ""
                tagText = ""
                inTagName = true
            case ">":
                inTagName = false
            case "/":
                guard let name = tag else { break }
                tag = nil
                let text = tagText
                tagText = ""
                if text.isEmpty == false, !name.hasPrefix("t") { emit(Substring(text)) }
                let field = Int(name.dropFirst()).flatMap { (1 ... 255).contains($0) ? $0 : nil }
                switch name.first {
                case "f": if let field { append(.footnote(field: field)) }
                case "x": if let field { append(.xref(field: field)) }
                case "t": append(.link(target: String(name.dropFirst()), label: text, style))
                default: break
                }
            default:
                break
            }
        }

        if paragraphs.count > 1, paragraphs[paragraphs.count - 1].runs.isEmpty { paragraphs.removeLast() }
        return FormattedText(paragraphs: paragraphs, numberInGutter: numberInGutter)
    }
}

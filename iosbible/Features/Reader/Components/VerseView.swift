import BibleKit
import SwiftUI

/// One verse: paragraphs, verse number, highlight, bookmark and note indicators, selection.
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
        if highlight != nil { parts.append(String(localized: "Highlighted")) }
        if isBookmarked { parts.append(String(localized: "Bookmarked")) }
        if hasNote { parts.append(String(localized: "Has note")) }
        if isSelected { parts.append(String(localized: "Selected")) }
        return parts.joined(separator: ", ")
    }

    private func indent(_ style: FormattedText.ParagraphStyle) -> CGFloat {
        if case .indent(let level) = style, level > 0 { CGFloat(level) * self.style.textSize * 1.1 } else { 0 }
    }
}

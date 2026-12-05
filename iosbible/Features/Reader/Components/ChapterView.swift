import BibleKit
import SwiftUI

/// The scrolling text of one chapter. Stateless: everything comes from `ReaderState`,
/// and taps are reported through callbacks.
struct ChapterView: View {
    let chapter: ChapterText
    let pericopes: [PericopeBlock]
    let marks: ChapterMarks
    let selection: Set<Int>
    let scrollTarget: Int?
    let style: ReaderStyle
    let onToggleVerse: (Int) -> Void
    let onStudyNote: (NoteReference) -> Void
    let onSwipe: (_ forward: Bool) -> Void
    let onScrollTargetHandled: () -> Void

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
                        .onTapGesture { onToggleVerse(verse) }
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
                onStudyNote(note)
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
            .onChange(of: scrollTarget) { scroll(proxy) }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        guard let verse = scrollTarget else { return }
        onScrollTargetHandled()
        Task { @MainActor in proxy.scrollTo(verse, anchor: .top) }
    }

    /// Headings placed before `verse`. Headings for verse 0 or past the end go with the nearest verse.
    private func headings(before verse: Int) -> [PericopeBlock] {
        pericopes.filter { block in
            min(max(block.ari.verse, 1), chapter.verses.count) == verse
        }
    }
}

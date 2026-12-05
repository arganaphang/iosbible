import BibleKit
import SwiftUI

/// Actions for the selected verses: highlight, copy, share, bookmark, note.
struct SelectionBar: View {
    let reference: String
    let shareText: String
    let selection: [Int]
    let marks: ChapterMarks
    let send: (ReaderIntent) -> Void

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text(reference)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Button("Clear Selection", systemImage: "xmark") { send(.clearSelection) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .controlSize(.small)
            }

            HStack(spacing: 10) {
                ForEach(HighlightColor.allCases) { color in
                    let active = !selection.isEmpty && selection.allSatisfy { marks.highlights[$0] == color }
                    Button { send(.highlight(color)) } label: {
                        Circle()
                            .fill(color.swatch)
                            .frame(width: 30, height: 30)
                            .overlay {
                                if active {
                                    Image(systemName: "checkmark")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.black.opacity(0.7))
                                }
                            }
                            .overlay(Circle().strokeBorder(.primary.opacity(0.15)))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Highlight \(Text(color.name))"))
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
                Button { send(.highlight(nil)) } label: {
                    Image(systemName: "eraser").frame(width: 44, height: 44)
                }
                .disabled(!selection.contains { marks.highlights[$0] != nil })
                .accessibilityLabel("Remove highlight")
            }

            HStack(spacing: 0) {
                action("Copy", "doc.on.doc") { send(.copySelection) }
                ShareLink(item: shareText) { actionLabel("Share", "square.and.arrow.up") }
                    .frame(maxWidth: .infinity)
                let bookmarked = selection.allSatisfy { marks.bookmarks.contains($0) }
                action(bookmarked ? "Unbookmark" : "Bookmark", bookmarked ? "bookmark.slash" : "bookmark") {
                    send(.toggleBookmark)
                }
                let hasNote = selection.count == 1 && marks.notes.contains(selection[0])
                action("Note", hasNote ? "note.text" : "square.and.pencil") { send(.editNoteForSelection) }
                    .disabled(selection.count != 1)
            }
        }
        .padding(16)
        .background(.regularMaterial, in: .rect(cornerRadius: 24))
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private func action(_ title: LocalizedStringKey, _ icon: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) { actionLabel(title, icon) }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
    }

    private func actionLabel(_ title: LocalizedStringKey, _ icon: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.title3)
            Text(title).font(.caption)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(.rect)
    }
}

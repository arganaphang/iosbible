import BibleKit
import SwiftData
import SwiftUI

/// Actions for the selected verses: copy, share, bookmark, highlight, note.
struct SelectionBar: View {
    @Environment(\.modelContext) private var context
    let bible: Bible
    let chapter: ChapterText
    let versionName: String
    @Binding var selection: Set<Int>
    let marks: ChapterMarks
    let onNote: (Ari) -> Void

    private var verses: [Int] { selection.sorted() }
    private var aris: [Ari] { verses.map { chapter.ari(verse: $0) } }
    private var store: MarkerStore { MarkerStore(context: context) }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text(reference)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Button("Clear Selection", systemImage: "xmark") { selection.removeAll() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .controlSize(.small)
            }

            HStack(spacing: 10) {
                ForEach(HighlightColor.allCases) { color in
                    let active = !verses.isEmpty && verses.allSatisfy { marks.highlights[$0] == color }
                    Button {
                        store.setHighlight(active ? nil : color, on: aris)
                    } label: {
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
                Button {
                    store.setHighlight(nil, on: aris)
                } label: {
                    Image(systemName: "eraser")
                        .frame(width: 44, height: 44)
                }
                .disabled(!verses.contains { marks.highlights[$0] != nil })
                .accessibilityLabel("Remove highlight")
            }

            HStack(spacing: 0) {
                action("Copy", "doc.on.doc") {
                    UIPasteboard.general.string = shareText
                    selection.removeAll()
                }
                ShareLink(item: shareText) {
                    actionLabel("Share", "square.and.arrow.up")
                }
                .frame(maxWidth: .infinity)
                let bookmarked = verses.allSatisfy { marks.bookmarks.contains($0) }
                action(bookmarked ? "Unbookmark" : "Bookmark", bookmarked ? "bookmark.slash" : "bookmark") {
                    store.toggleBookmarks(aris)
                }
                action("Note", verses.count == 1 && marks.notes.contains(verses[0]) ? "note.text" : "square.and.pencil") {
                    if let first = aris.first { onNote(first) }
                }
                .disabled(verses.count != 1)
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

    /// "Kejadian 1:1-3, 5"
    private var reference: String {
        guard let first = aris.first else { return "" }
        var ranges: [(Int, Int)] = []
        for v in verses {
            if let last = ranges.last, last.1 == v - 1 { ranges[ranges.count - 1].1 = v } else { ranges.append((v, v)) }
        }
        let list = ranges.map { $0.0 == $0.1 ? "\($0.0)" : "\($0.0)-\($0.1)" }.joined(separator: ", ")
        return "\(bible.reference(first.chapterStart)):\(list)"
    }

    private var shareText: String {
        let body = verses.map { v in
            let text = VerseFormatter.plainText(chapter.verses[v - 1]).trimmingCharacters(in: .whitespaces)
            return verses.count > 1 ? "\(v) \(text)" : text
        }.joined(separator: " ")
        return "\(body)\n— \(reference) (\(versionName))"
    }
}

/// Edits the note on one verse. Saving empty text deletes the note.
struct NoteEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let ari: Ari
    let reference: String
    let verseText: String
    @State private var text = ""
    @State private var loaded = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(verseText)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Section("Note") {
                    TextEditor(text: $text)
                        .frame(minHeight: 180)
                        .focused($focused)
                }
                if loaded, !MarkerStore(context: context).note(on: ari).isEmpty {
                    Section {
                        Button("Delete Note", role: .destructive) {
                            MarkerStore(context: context).setNote("", on: ari)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(reference)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        MarkerStore(context: context).setNote(text, on: ari)
                        dismiss()
                    }
                }
            }
            .onAppear {
                guard !loaded else { return }
                text = MarkerStore(context: context).note(on: ari)
                loaded = true
                focused = true
            }
        }
    }
}

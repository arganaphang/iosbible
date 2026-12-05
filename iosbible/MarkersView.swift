import BibleKit
import SwiftData
import SwiftUI

/// Lists bookmarks, highlights and notes; tapping one opens that verse.
struct MarkersView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Marker.modifiedAt, order: .reverse) private var markers: [Marker]
    @State private var kind: Marker.Kind = .bookmark
    let bible: Bible
    let onOpen: (Ari) -> Void

    var body: some View {
        NavigationStack {
            List {
                ForEach(filtered) { marker in
                    Button { onOpen(marker.verse) } label: {
                        MarkerRow(marker: marker, bible: bible)
                    }
                    .buttonStyle(.plain)
                }
                .onDelete { offsets in
                    let store = MarkerStore(context: context)
                    for i in offsets { store.delete(filtered[i]) }
                }
            }
            .overlay {
                if filtered.isEmpty { emptyState }
            }
            .safeAreaInset(edge: .top) {
                Picker("Kind", selection: $kind) {
                    Text("Bookmarks").tag(Marker.Kind.bookmark)
                    Text("Highlights").tag(Marker.Kind.highlight)
                    Text("Notes").tag(Marker.Kind.note)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
            .navigationTitle("My Marks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var filtered: [Marker] { markers.filter { $0.kind == kind } }

    @ViewBuilder private var emptyState: some View {
        switch kind {
        case .bookmark:
            ContentUnavailableView("No Bookmarks", systemImage: "bookmark",
                                   description: Text("Tap a verse, then Bookmark."))
        case .highlight:
            ContentUnavailableView("No Highlights", systemImage: "highlighter",
                                   description: Text("Tap a verse, then pick a colour."))
        case .note:
            ContentUnavailableView("No Notes", systemImage: "note.text",
                                   description: Text("Tap a verse, then Note."))
        }
    }
}

private struct MarkerRow: View {
    let marker: Marker
    let bible: Bible

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if marker.kind == .highlight {
                RoundedRectangle(cornerRadius: 3)
                    .fill(marker.highlightColor.swatch)
                    .frame(width: 6)
                    .accessibilityLabel(Text(marker.highlightColor.name))
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(bible.reference(marker.verse)).font(.headline)
                    Spacer()
                    Text(marker.modifiedAt, format: .dateTime.day().month(.abbreviated).year())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if marker.kind == .note {
                    Text(marker.text).lineLimit(3)
                }
                if let verse = bible.verse(marker.verse) {
                    Text(VerseFormatter.plainText(verse))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(marker.kind == .note ? 1 : 3)
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
    }
}

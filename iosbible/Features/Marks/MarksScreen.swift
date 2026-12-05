import BibleKit
import SwiftUI

/// Lists bookmarks, highlights and notes; tapping one opens that verse.
struct MarksScreen: View {
    @Environment(\.dismiss) private var dismiss
    @State private var store: Store<MarksFeature>
    let bible: Bible
    let onOpen: (Ari) -> Void

    init(store: Store<MarksFeature>, bible: Bible, onOpen: @escaping (Ari) -> Void) {
        _store = State(initialValue: store)
        self.bible = bible
        self.onOpen = onOpen
    }

    var body: some View {
        let items = store.state.items
        NavigationStack {
            List {
                ForEach(items) { item in
                    Button { onOpen(item.verse) } label: {
                        MarkerRow(item: item, bible: bible)
                    }
                    .buttonStyle(.plain)
                }
                .onDelete { offsets in store.send(.delete(offsets.map { items[$0] })) }
            }
            .overlay {
                if items.isEmpty { emptyState }
            }
            .safeAreaInset(edge: .top) {
                Picker("Kind", selection: store.binding({ $0.kind }, send: MarksIntent.selectKind)) {
                    Text("Bookmarks").tag(MarkerKind.bookmark)
                    Text("Highlights").tag(MarkerKind.highlight)
                    Text("Notes").tag(MarkerKind.note)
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
            .task { store.send(.start) }
        }
    }

    @ViewBuilder private var emptyState: some View {
        switch store.state.kind {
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
    let item: MarkerItem
    let bible: Bible

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if item.kind == .highlight {
                RoundedRectangle(cornerRadius: 3)
                    .fill(item.color.swatch)
                    .frame(width: 6)
                    .accessibilityLabel(Text(item.color.name))
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(bible.reference(item.verse)).font(.headline)
                    Spacer()
                    Text(item.modifiedAt, format: .dateTime.day().month(.abbreviated).year())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if item.kind == .note {
                    Text(item.text).lineLimit(3)
                }
                if let verse = bible.verse(item.verse) {
                    Text(VerseFormatter.plainText(verse))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(item.kind == .note ? 1 : 3)
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
    }
}

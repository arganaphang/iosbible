import BibleKit
import SwiftUI

struct BookChapterPicker: View {
    let bible: Bible
    let current: Ari
    let onSelect: (Ari) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var path: [Book] = []
    @State private var query = ""

    var body: some View {
        NavigationStack(path: $path) {
            List {
                ForEach(sections, id: \.title) { section in
                    Section(section.title) {
                        ForEach(section.books) { book in
                            Button {
                                if book.chapterCount == 1 {
                                    onSelect(Ari(book: book.id, chapter: 1))
                                } else {
                                    path.append(book)
                                }
                            } label: {
                                HStack {
                                    Text(book.shortName)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if book.id == current.book {
                                        Image(systemName: "checkmark").foregroundStyle(.tint)
                                    }
                                    Text("\(book.chapterCount)")
                                        .font(.footnote.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                        .accessibilityLabel("\(book.chapterCount) chapters")
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Book")
            .navigationTitle("Books")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .navigationDestination(for: Book.self) { book in
                ChapterGrid(book: book, current: current, onSelect: onSelect)
            }
        }
    }

    private struct BookSection {
        let title: String
        let books: [Book]
    }

    private var sections: [BookSection] {
        let books = query.isEmpty ? bible.books : bible.books.filter {
            $0.shortName.localizedCaseInsensitiveContains(query)
                || ($0.abbreviation?.localizedCaseInsensitiveContains(query) ?? false)
        }
        let groups: [(String, (Book) -> Bool)] = [
            (String(localized: "Old Testament"), { $0.id < 39 }),
            (String(localized: "New Testament"), { (39 ... 65).contains($0.id) }),
            (String(localized: "Other Books"), { $0.id > 65 }),
        ]
        return groups.compactMap { title, include in
            let list = books.filter(include)
            return list.isEmpty ? nil : BookSection(title: title, books: list)
        }
    }
}

private struct ChapterGrid: View {
    let book: Book
    let current: Ari
    let onSelect: (Ari) -> Void

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 56), spacing: 10)], spacing: 10) {
                ForEach(1 ... book.chapterCount, id: \.self) { chapter in
                    let isCurrent = book.id == current.book && chapter == current.chapter
                    Button { onSelect(Ari(book: book.id, chapter: chapter)) } label: {
                        Text("\(chapter)")
                            .font(.body.monospacedDigit())
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary.opacity(0.6)),
                                        in: .rect(cornerRadius: 10))
                            .foregroundStyle(isCurrent ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Chapter \(chapter)")
                    .accessibilityAddTraits(isCurrent ? .isSelected : [])
                }
            }
            .padding()
        }
        .navigationTitle(book.shortName)
    }
}

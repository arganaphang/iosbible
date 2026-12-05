import Foundation

/// One opened Bible version. Read-only and safe to share across threads.
///
/// ```swift
/// let bible = try Bible(contentsOf: url)          // .yes or .yes.gz
/// let john3 = try bible.chapter(book: 42, chapter: 3)
/// let verse = VerseFormatter.format(john3.verses[15])
/// ```
public final class Bible: Sendable {
    public let info: VersionInfo
    /// Books in file order. Not every version has all 66, and ids may skip.
    public let books: [Book]

    private let reader: Yes2Reader
    private let booksById: [Int: Book]

    /// Opens a YES2 file. Gzip-compressed files are decompressed in memory.
    public convenience init(contentsOf url: URL) throws {
        let data = try Data(contentsOf: url, options: .alwaysMapped)
        try self.init(data: data)
    }

    public init(data: Data) throws {
        reader = try Yes2Reader(data: Gzip.decompressIfNeeded(data))
        info = reader.info
        books = reader.books
        booksById = Dictionary(reader.books.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    public func book(id: Int) -> Book? { booksById[id] }

    /// The book that follows `id` in file order.
    public func book(after id: Int) -> Book? {
        guard let i = books.firstIndex(where: { $0.id == id }), i + 1 < books.count else { return nil }
        return books[i + 1]
    }

    public func book(before id: Int) -> Book? {
        guard let i = books.firstIndex(where: { $0.id == id }), i > 0 else { return nil }
        return books[i - 1]
    }

    public func chapter(book id: Int, chapter: Int) throws -> ChapterText {
        guard let book = booksById[id] else { throw BibleError.notFound }
        return try reader.chapter(book: book, chapter: chapter)
    }

    /// Raw text of one verse, or nil if it does not exist.
    public func verse(_ ari: Ari) -> String? {
        guard ari.verse >= 1, let chapter = try? chapter(book: ari.book, chapter: ari.chapter),
              ari.verse <= chapter.verses.count else { return nil }
        return chapter.verses[ari.verse - 1]
    }

    /// Section headings in this chapter, in verse order.
    public func pericopes(book: Int, chapter: Int) -> [PericopeBlock] {
        (try? reader.pericopes(book: book, chapter: chapter)) ?? []
    }

    /// Footnote content (with `@` markup) for `arif = ari << 8 | field`.
    public func footnote(arif: Int) -> String? { reader.footnote(arif: arif) }

    /// Cross-reference content (with `@` markup) for `arif = ari << 8 | field`.
    public func xref(arif: Int) -> String? { reader.xref(arif: arif) }

    public var hasFootnotes: Bool { reader.hasFootnotes }
    public var hasXrefs: Bool { reader.hasXrefs }

    /// Human-readable reference such as "John 3:16", "John 3" or "Gen 1:1-5".
    public func reference(_ ari: Ari, through end: Ari? = nil) -> String {
        let name = booksById[ari.book]?.shortName ?? OsisBookNames.name(forBookId: ari.book) ?? "[\(ari.book)]"
        var s = ari.verse == 0 ? "\(name) \(ari.chapter)" : "\(name) \(ari.chapter):\(ari.verse)"
        if let end, end != ari {
            if end.book != ari.book {
                s += " – " + reference(end)
            } else if end.chapter != ari.chapter {
                s += end.verse == 0 ? "–\(end.chapter)" : "–\(end.chapter):\(end.verse)"
            } else if end.verse != 0 {
                s += "-\(end.verse)"
            }
        }
        return s
    }
}

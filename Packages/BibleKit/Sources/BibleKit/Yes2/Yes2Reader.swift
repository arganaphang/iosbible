import Foundation

/// Parser for YES2 Bible files (upstream `Yes2Reader` and the `section/` classes).
///
/// Layout: 8-byte magic, int32 index size, section index, then per section a Bintex
/// attribute map followed by its content. Sections may be `snappy-blocks` compressed;
/// offsets stored inside a section always refer to its uncompressed bytes.
final class Yes2Reader: Sendable {
    static let magic: [UInt8] = [0x98, 0x58, 0x0D, 0x0A, 0x00, 0x5D, 0xE0]

    let info: VersionInfo
    let books: [Book]

    private let text: any ByteSource
    private let pericopes: KeyedIndex?
    private let xrefs: KeyedIndex?
    private let footnotes: KeyedIndex?

    init(data: Data) throws {
        let file = DataSource(data: data)
        guard data.count >= 8 else { throw BibleError.notABibleFile }
        let header = try file.bytes(at: 0, length: 8)
        guard Array(header[0 ..< 7]) == Self.magic else { throw BibleError.notABibleFile }
        guard header[7] == 2 else { throw BibleError.unsupportedFormat(version: Int(header[7])) }

        let sections = try Self.readSections(file)

        func content(_ name: String) throws -> (any ByteSource)? {
            guard let entry = sections[name] else { return nil }
            var r = ByteReader(file, position: entry.attributesStart)
            let attributes = try r.valueMap()
            let raw = SliceSource(base: file, start: entry.attributesStart + entry.attributesSize, count: entry.contentSize)
            switch attributes.string("compression.name") {
            case nil:
                return raw
            case "snappy-blocks":
                guard let info = attributes.map("compression.info") else { throw BibleError.corrupt("\(name) compression info") }
                return try SnappyBlockSource(base: raw, info: info)
            case let other?:
                throw BibleError.corrupt("unknown compression \(other)")
            }
        }

        guard let versionInfo = try content("versionInfo") else { throw BibleError.missingSection("versionInfo") }
        guard let booksInfo = try content("booksInfo") else { throw BibleError.missingSection("booksInfo") }
        guard let text = try content("text") else { throw BibleError.missingSection("text") }

        self.info = try Self.readVersionInfo(versionInfo)
        self.books = try Self.readBooks(booksInfo)
        self.text = text
        self.pericopes = try content("pericopes").map(Self.readPericopeIndex)
        self.xrefs = try content("xrefs").map(Self.readNoteIndex)
        self.footnotes = try content("footnotes").map(Self.readNoteIndex)
    }

    // MARK: Section index

    private struct SectionEntry {
        let attributesStart: Int
        let attributesSize: Int
        let contentSize: Int
    }

    private static func readSections(_ file: DataSource) throws -> [String: SectionEntry] {
        var r = ByteReader(file, position: 8)
        let indexSize = try r.int()
        let indexVersion = try r.uint8()
        guard indexVersion == 1 else { throw BibleError.corrupt("section index version \(indexVersion)") }
        let count = try r.int()
        var raw: [(String, Int, Int, Int)] = []
        for _ in 0 ..< count {
            let name = String(latin1: try r.bytes(Int(try r.uint8())))
            let offset = try r.int()
            let attributesSize = try r.int()
            let contentSize = try r.int()
            r.skip(4)
            raw.append((name, offset, attributesSize, contentSize))
        }
        let dataStart = 17 + indexSize
        guard r.position == dataStart else { throw BibleError.corrupt("section index size") }
        var result = [String: SectionEntry]()
        for (name, offset, attributesSize, contentSize) in raw {
            let start = dataStart + offset
            guard offset >= 0, attributesSize >= 0, contentSize >= 0,
                  start + attributesSize + contentSize <= file.count else {
                throw BibleError.corrupt("section \(name) out of bounds")
            }
            result[name] = SectionEntry(attributesStart: start, attributesSize: attributesSize, contentSize: contentSize)
        }
        return result
    }

    // MARK: versionInfo / booksInfo

    private static func readVersionInfo(_ source: any ByteSource) throws -> VersionInfo {
        var r = ByteReader(source)
        let m = try r.valueMap()
        return VersionInfo(
            shortName: m.string("shortName"),
            longName: m.string("longName"),
            description: m.string("description"),
            locale: m.string("locale"),
            bookCount: m.int("book_count"),
            hasPericopes: m.int("hasPericopes") != 0,
            textEncoding: m.int("textEncoding", default: 2)
        )
    }

    private static func readBooks(_ source: any ByteSource) throws -> [Book] {
        var r = ByteReader(source)
        let count = try r.int()
        var books = [Book]()
        for _ in 0 ..< max(0, count) {
            let m = try r.valueMap()
            let id = m.int("bookId", default: -1)
            let chapterCount = m.int("chapter_count")
            guard id >= 0,
                  let verseCounts = m.intArray("verse_counts"),
                  let chapterOffsets = m.intArray("chapter_offsets"),
                  verseCounts.count >= chapterCount, chapterOffsets.count >= chapterCount
            else { throw BibleError.corrupt("book entry") }
            books.append(Book(
                id: id,
                shortName: m.string("shortName") ?? "",
                abbreviation: m.string("abbreviation"),
                verseCounts: Array(verseCounts.prefix(chapterCount)),
                offset: m.int("offset"),
                chapterOffsets: chapterOffsets
            ))
        }
        return books
    }

    // MARK: text

    func chapter(book: Book, chapter: Int) throws -> ChapterText {
        guard chapter >= 1, chapter <= book.chapterCount else { throw BibleError.notFound }
        var r = ByteReader(text, position: book.offset + book.chapterOffsets[chapter - 1])
        let count = book.verseCounts[chapter - 1]
        var verses = [String]()
        verses.reserveCapacity(count)
        for _ in 0 ..< count {
            let bytes = try r.bytes(try r.varUint())
            // textEncoding 1 is 7-bit ASCII, which UTF-8 decoding also covers.
            verses.append(String(decoding: bytes, as: UTF8.self))
        }
        return ChapterText(book: book.id, chapter: chapter, verses: verses)
    }

    // MARK: pericopes

    /// Sorted keys plus offsets of entries relative to `dataStart`, over a section source.
    private struct KeyedIndex: Sendable {
        let keys: [UInt32]
        let offsets: [Int]
        let dataStart: Int
        let source: any ByteSource

        /// Index of the first key >= `key` (keys compared unsigned).
        func lowerBound(_ key: UInt32) -> Int {
            var lo = 0, hi = keys.count
            while lo < hi {
                let mid = (lo + hi) / 2
                if keys[mid] < key { lo = mid + 1 } else { hi = mid }
            }
            return lo
        }

        func reader(at i: Int) -> ByteReader { ByteReader(source, position: dataStart + offsets[i]) }
    }

    private static func readPericopeIndex(_ source: any ByteSource) throws -> KeyedIndex {
        var r = ByteReader(source)
        let version = try r.uint8()
        guard version == 2 || version == 3 else { throw BibleError.corrupt("pericope index version \(version)") }
        _ = try r.int()
        let count = max(0, try r.int())
        var aris = [UInt32](), offsets = [Int]()
        aris.reserveCapacity(count)
        offsets.reserveCapacity(count)
        var lastAri = 0, lastOffset = 0
        for _ in 0 ..< count {
            if version == 2 {
                lastAri = try r.int()
                lastOffset = try r.int()
            } else {
                let a = try r.uint16()
                lastAri = a & 0x8000 == 0 ? (a << 16 | (try r.uint16())) : lastAri + (a & 0x7FFF)
                lastOffset += try r.uint16()
            }
            aris.append(UInt32(truncatingIfNeeded: lastAri))
            offsets.append(lastOffset)
        }
        return KeyedIndex(keys: aris, offsets: offsets, dataStart: r.position, source: source)
    }

    func pericopes(book: Int, chapter: Int) throws -> [PericopeBlock] {
        guard let index = pericopes else { return [] }
        let chapterAri = Ari(book: book, chapter: chapter)
        var i = index.lowerBound(UInt32(chapterAri.rawValue))
        var result = [PericopeBlock]()
        while i < index.keys.count {
            let ari = Ari(rawValue: Int(index.keys[i]))
            guard ari.chapterStart == chapterAri else { break }
            var r = index.reader(at: i)
            let version = try r.uint8()
            guard version == 4 else { throw BibleError.corrupt("pericope block version \(version)") }
            let title = try r.valueString() ?? ""
            var parallels = [String]()
            for _ in 0 ..< Int(try r.uint8()) {
                if let p = try r.valueString() { parallels.append(p) }
            }
            result.append(PericopeBlock(ari: ari, title: title, parallels: parallels))
            i += 1
        }
        return result
    }

    // MARK: xrefs / footnotes

    private static func readNoteIndex(_ source: any ByteSource) throws -> KeyedIndex {
        var r = ByteReader(source)
        let version = try r.uint8()
        guard version == 1 else { throw BibleError.corrupt("note section version \(version)") }
        let count = max(0, try r.int())
        var arifs = [UInt32]()
        arifs.reserveCapacity(count)
        for _ in 0 ..< count { arifs.append(UInt32(bitPattern: try r.int32())) }
        var offsets = [Int]()
        offsets.reserveCapacity(count)
        for _ in 0 ..< count { offsets.append(try r.int()) }
        return KeyedIndex(keys: arifs, offsets: offsets, dataStart: r.position, source: source)
    }

    func xref(arif: Int) -> String? { note(in: xrefs, arif: arif) }
    func footnote(arif: Int) -> String? { note(in: footnotes, arif: arif) }

    private func note(in index: KeyedIndex?, arif: Int) -> String? {
        guard let index else { return nil }
        let key = UInt32(truncatingIfNeeded: arif)
        let i = index.lowerBound(key)
        guard i < index.keys.count, index.keys[i] == key else { return nil }
        var r = index.reader(at: i)
        return try? r.valueString()
    }

    var hasXrefs: Bool { xrefs != nil }
    var hasFootnotes: Bool { footnotes != nil }
}

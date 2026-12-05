import Foundation

/// Writes small uncompressed YES2 files for tests (same as the BibleKit package tests' builder).
struct Yes2Builder {
    struct BookSpec {
        var id: Int
        var name: String
        var chapters: [[String]]
    }

    var shortName = "TST"
    var books: [BookSpec] = []
    /// (ari, title, parallels)
    var pericopes: [(Int, String, [String])] = []
    var xrefs: [(Int, String)] = []
    var footnotes: [(Int, String)] = []

    func build() -> Data {
        var sections: [(String, [UInt8])] = []

        sections.append(("versionInfo", TestBintex.map([
            "version": .int(3), "shortName": .string(shortName), "longName": .string("Test Version"),
            "locale": .string("en"), "book_count": .int(books.count),
            "hasPericopes": .int(pericopes.isEmpty ? 0 : 1), "textEncoding": .int(2),
        ])))

        var text = [UInt8]()
        var booksInfo = TestBintex.int32(books.count)
        for book in books {
            let bookOffset = text.count
            var chapterOffsets = [Int]()
            for chapter in book.chapters {
                chapterOffsets.append(text.count - bookOffset)
                for verse in chapter {
                    let b = Array(verse.utf8)
                    text += TestBintex.varUint(b.count) + b
                }
            }
            chapterOffsets.append(text.count - bookOffset)
            booksInfo += TestBintex.map([
                "version": .int(3), "bookId": .int(book.id), "shortName": .string(book.name),
                "offset": .int(bookOffset), "chapter_count": .int(book.chapters.count),
                "verse_counts": .ints(book.chapters.map(\.count)), "chapter_offsets": .ints(chapterOffsets),
            ])
        }
        sections.append(("booksInfo", booksInfo))
        sections.append(("text", text))

        if !pericopes.isEmpty {
            var blocks = [UInt8]()
            var index = [UInt8]()
            var lastAri = 0, lastOffset = 0
            for (ari, title, parallels) in pericopes {
                let offset = blocks.count
                blocks += [4] + TestBintex.string(title) + [UInt8(parallels.count)] + parallels.flatMap(TestBintex.string)
                let delta = ari - lastAri
                if delta >= 0, delta <= 0x7FFF {
                    index += TestBintex.uint16(0x8000 | delta)
                } else {
                    index += TestBintex.uint16(ari >> 16) + TestBintex.uint16(ari & 0xFFFF)
                }
                index += TestBintex.uint16(offset - lastOffset)
                lastAri = ari
                lastOffset = offset
            }
            sections.append(("pericopes", [3] + TestBintex.int32(0) + TestBintex.int32(pericopes.count) + index + blocks))
        }

        func noteSection(_ entries: [(Int, String)]) -> [UInt8] {
            var contents = [UInt8]()
            var offsets = [Int]()
            for (_, s) in entries {
                offsets.append(contents.count)
                contents += TestBintex.string(s)
            }
            return [1] + TestBintex.int32(entries.count) + entries.flatMap { TestBintex.int32($0.0) }
                + offsets.flatMap(TestBintex.int32) + contents
        }
        if !xrefs.isEmpty { sections.append(("xrefs", noteSection(xrefs))) }
        if !footnotes.isEmpty { sections.append(("footnotes", noteSection(footnotes))) }

        var entries = [UInt8]()
        var body = [UInt8]()
        for (name, content) in sections {
            let attributes: [UInt8] = [0x90]
            entries += [UInt8(name.utf8.count)] + Array(name.utf8) + TestBintex.int32(body.count)
                + TestBintex.int32(attributes.count) + TestBintex.int32(content.count) + [0, 0, 0, 0]
            body += attributes + content
        }
        let header: [UInt8] = [0x98, 0x58, 0x0D, 0x0A, 0x00, 0x5D, 0xE0, 0x02]
        let file = header + TestBintex.int32(entries.count) + [1] + TestBintex.int32(sections.count) + entries + body + [0]
        return Data(file)
    }
}

enum TestBintex {
    enum V {
        case int(Int)
        case string(String)
        case ints([Int])
    }

    static func int32(_ v: Int) -> [UInt8] {
        let u = UInt32(truncatingIfNeeded: v)
        return [UInt8(u >> 24), UInt8(u >> 16 & 0xFF), UInt8(u >> 8 & 0xFF), UInt8(u & 0xFF)]
    }

    static func uint16(_ v: Int) -> [UInt8] { [UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF)] }

    static func varUint(_ v: Int) -> [UInt8] {
        switch v {
        case 0 ..< 0x80: [UInt8(v)]
        case 0 ..< 0x4000: [UInt8(0x80 | v >> 8), UInt8(v & 0xFF)]
        case 0 ..< 0x20_0000: [UInt8(0xC0 | v >> 16), UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF)]
        default: [0xF0] + int32(v)
        }
    }

    /// Always the 16-bit long form, so any text round-trips.
    static func string(_ s: String) -> [UInt8] {
        let units = Array(s.utf16)
        return [0x73] + int32(units.count) + units.flatMap { [UInt8($0 >> 8), UInt8($0 & 0xFF)] }
    }

    static func value(_ v: V) -> [UInt8] {
        switch v {
        case .int(let i): [0x40] + int32(i)
        case .string(let s): string(s)
        case .ints(let a): [0xCC] + int32(a.count) + a.flatMap(int32)
        }
    }

    static func map(_ m: [String: V]) -> [UInt8] {
        [0x91, UInt8(m.count)] + m.sorted { $0.key < $1.key }.flatMap { [UInt8($0.key.utf8.count)] + Array($0.key.utf8) + value($0.value) }
    }
}

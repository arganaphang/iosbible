import Foundation
import Testing
@testable import BibleKit

struct Yes2ReaderTests {
    static let sample: Data = {
        var b = Yes2Builder()
        b.books = [
            .init(id: 0, name: "Genesis", chapters: [["In the beginning.", "@@@^Second @9verse@7.@<f1@>@/"], ["Chapter two."]]),
            .init(id: 42, name: "John", chapters: [["Jn 1:1"]]),
        ]
        b.pericopes = [
            (Ari(book: 0, chapter: 1, verse: 1).rawValue, "Creation", ["Jn 1:1-3"]),
            (Ari(book: 0, chapter: 2, verse: 1).rawValue, "Rest", []),
            (Ari(book: 42, chapter: 1, verse: 1).rawValue, "The Word", []),
        ]
        b.footnotes = [(Ari(book: 0, chapter: 1, verse: 2).field(1), "Or @9heavens@7")]
        b.xrefs = [(Ari(book: 0, chapter: 1, verse: 1).field(1), "@<to:John.1.1@>Jn 1:1@/")]
        return b.build()
    }()

    @Test func readsVersionAndBooks() throws {
        let bible = try Bible(data: Self.sample)
        #expect(bible.info.shortName == "TST")
        #expect(bible.info.hasPericopes)
        #expect(bible.books.map(\.id) == [0, 42])
        #expect(bible.book(id: 0)?.verseCounts == [2, 1])
        #expect(bible.book(after: 0)?.shortName == "John")
        #expect(bible.book(id: 1) == nil)
    }

    @Test func readsChapters() throws {
        let bible = try Bible(data: Self.sample)
        #expect(try bible.chapter(book: 0, chapter: 1).verses == ["In the beginning.", "@@@^Second @9verse@7.@<f1@>@/"])
        #expect(try bible.chapter(book: 0, chapter: 2).verses == ["Chapter two."])
        #expect(bible.verse(Ari(book: 42, chapter: 1, verse: 1)) == "Jn 1:1")
        #expect(throws: BibleError.notFound) { try bible.chapter(book: 0, chapter: 3) }
    }

    @Test func readsPericopesPerChapter() throws {
        let bible = try Bible(data: Self.sample)
        let gen1 = bible.pericopes(book: 0, chapter: 1)
        #expect(gen1.map(\.title) == ["Creation"])
        #expect(gen1.first?.parallels == ["Jn 1:1-3"])
        #expect(bible.pericopes(book: 0, chapter: 2).map(\.title) == ["Rest"])
        #expect(bible.pericopes(book: 42, chapter: 1).first?.ari == Ari(book: 42, chapter: 1, verse: 1))
        #expect(bible.pericopes(book: 1, chapter: 1).isEmpty)
    }

    @Test func readsNotes() throws {
        let bible = try Bible(data: Self.sample)
        #expect(bible.footnote(arif: Ari(book: 0, chapter: 1, verse: 2).field(1)) == "Or @9heavens@7")
        #expect(bible.footnote(arif: Ari(book: 0, chapter: 1, verse: 2).field(2)) == nil)
        #expect(bible.xref(arif: Ari(book: 0, chapter: 1, verse: 1).field(1)) == "@<to:John.1.1@>Jn 1:1@/")
    }

    @Test func rejectsOtherFiles() {
        #expect(throws: BibleError.notABibleFile) { try Bible(data: Data("hello world".utf8)) }
        var yes1 = [UInt8](Self.sample)
        yes1[7] = 1
        #expect(throws: BibleError.unsupportedFormat(version: 1)) { try Bible(data: Data(yes1)) }
    }
}

/// Real-world file: KJV from the Alkitab server (public domain), snappy-compressed sections.
struct KJVTests {
    static let bible = try! Bible(contentsOf: Fixtures.kjv)

    @Test func versionInfo() {
        #expect(Self.bible.info.shortName == "KJV")
        #expect(Self.bible.info.locale == "en")
        #expect(Self.bible.books.count == 66)
        #expect(Self.bible.book(id: 0)?.chapterCount == 50)
        #expect(Self.bible.book(id: 18)?.chapterCount == 150)
    }

    @Test func john3_16() throws {
        let verse = try #require(Self.bible.verse(Ari(book: 42, chapter: 3, verse: 16)))
        #expect(verse.hasPrefix("@@"))
        #expect(VerseFormatter.plainText(verse).hasPrefix("For God so loved the world"))
        #expect(VerseFormatter.plainText(verse).hasSuffix("everlasting life."))
    }

    @Test func everyChapterDecodes() throws {
        var verses = 0
        for book in Self.bible.books {
            for c in 1 ... book.chapterCount {
                verses += try Self.bible.chapter(book: book.id, chapter: c).verses.count
            }
        }
        #expect(verses == 31102)
    }

    @Test func lastVerse() {
        #expect(Self.bible.verse(Ari(book: 65, chapter: 22, verse: 21))?.contains("Amen") == true)
    }

    @Test func pericopes() {
        var count = 0
        for book in Self.bible.books {
            for c in 1 ... book.chapterCount { count += Self.bible.pericopes(book: book.id, chapter: c).count }
        }
        #expect(count == 138)
    }
}

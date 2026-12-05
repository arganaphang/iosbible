import Foundation

/// A verse address packed as `bookId << 16 | chapter << 8 | verse` (upstream `Ari`).
/// `bookId` is 0-based (Genesis = 0); chapter and verse are 1-based; verse 0 means the whole chapter.
public struct Ari: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let rawValue: Int

    public init(rawValue: Int) { self.rawValue = rawValue & 0x00FF_FFFF }

    public init(book: Int, chapter: Int, verse: Int = 0) {
        rawValue = (book & 0xFF) << 16 | (chapter & 0xFF) << 8 | (verse & 0xFF)
    }

    public var book: Int { (rawValue >> 16) & 0xFF }
    public var chapter: Int { (rawValue >> 8) & 0xFF }
    public var verse: Int { rawValue & 0xFF }
    /// The same chapter with verse 0.
    public var chapterStart: Ari { Ari(rawValue: rawValue & 0x00FF_FF00) }

    /// Address of a footnote or cross-reference inside this verse (`ari << 8 | field`).
    public func field(_ field: Int) -> Int { rawValue << 8 | (field & 0xFF) }

    public static func < (a: Ari, b: Ari) -> Bool { a.rawValue < b.rawValue }

    public var description: String { "\(book):\(chapter):\(verse)" }
}

/// An inclusive span of verses. A verse of 0 at either end means "whole chapter".
public struct AriRange: Hashable, Sendable {
    public let start: Ari
    public let end: Ari

    public init(start: Ari, end: Ari) {
        self.start = start
        self.end = end
    }
}

public struct VersionInfo: Hashable, Sendable {
    public let shortName: String?
    public let longName: String?
    public let description: String?
    public let locale: String?
    public let bookCount: Int
    public let hasPericopes: Bool
    /// 1 = ASCII, 2 = UTF-8.
    public let textEncoding: Int
}

public struct Book: Hashable, Sendable, Identifiable {
    /// 0-based; 0...65 are Genesis to Revelation, higher ids are deuterocanonical books.
    public let id: Int
    public let shortName: String
    public let abbreviation: String?
    /// Number of verses in each chapter, index 0 = chapter 1.
    public let verseCounts: [Int]

    public var chapterCount: Int { verseCounts.count }

    public func verseCount(chapter: Int) -> Int {
        chapter >= 1 && chapter <= verseCounts.count ? verseCounts[chapter - 1] : 0
    }

    // Location of this book's text inside the text section.
    let offset: Int
    let chapterOffsets: [Int]
}

/// The raw verse strings of one chapter, still carrying `@` markup.
public struct ChapterText: Hashable, Sendable {
    public let book: Int
    public let chapter: Int
    /// Index 0 = verse 1.
    public let verses: [String]

    public func ari(verse: Int) -> Ari { Ari(book: book, chapter: chapter, verse: verse) }
}

/// A section heading shown before the verse at `ari`.
public struct PericopeBlock: Hashable, Sendable {
    public let ari: Ari
    public let title: String
    /// Parallel passages, as display strings (e.g. "Mrk 1:1-8").
    public let parallels: [String]
}

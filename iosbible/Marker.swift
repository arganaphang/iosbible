import BibleKit
import Foundation
import SwiftData

/// A bookmark, highlight or note on one verse. Keyed by ari, so it shows in every version.
@Model
final class Marker {
    enum Kind: Int, Codable, CaseIterable {
        case bookmark = 1, note = 2, highlight = 3
    }

    var kindRaw: Int
    /// `book << 16 | chapter << 8 | verse`
    var ari: Int
    /// Note text; unused for bookmarks and highlights.
    var text: String
    /// `HighlightColor` raw value; unused for other kinds.
    var color: Int
    var createdAt: Date
    var modifiedAt: Date

    init(kind: Kind, ari: Ari, text: String = "", color: Int = 0) {
        kindRaw = kind.rawValue
        self.ari = ari.rawValue
        self.text = text
        self.color = color
        createdAt = .now
        modifiedAt = .now
    }

    var kind: Kind { Kind(rawValue: kindRaw) ?? .bookmark }
    var verse: Ari { Ari(rawValue: ari) }
    var highlightColor: HighlightColor { HighlightColor(rawValue: color) ?? .yellow }
}

/// What is marked on each verse of one chapter, for drawing.
struct ChapterMarks {
    var highlights: [Int: HighlightColor] = [:]
    var bookmarks: Set<Int> = []
    var notes: Set<Int> = []

    init() {}

    init(_ markers: [Marker], chapter: Ari) {
        for m in markers where m.verse.chapterStart == chapter {
            switch m.kind {
            case .highlight: highlights[m.verse.verse] = m.highlightColor
            case .bookmark: bookmarks.insert(m.verse.verse)
            case .note: notes.insert(m.verse.verse)
            }
        }
    }
}

/// Edits markers so there is at most one of each kind per verse.
@MainActor
struct MarkerStore {
    let context: ModelContext

    func markers(_ kind: Marker.Kind, on aris: [Ari]) -> [Marker] {
        let kindRaw = kind.rawValue
        let raw = aris.map(\.rawValue)
        let descriptor = FetchDescriptor<Marker>(predicate: #Predicate { $0.kindRaw == kindRaw && raw.contains($0.ari) })
        return (try? context.fetch(descriptor)) ?? []
    }

    func isBookmarked(_ aris: [Ari]) -> Bool {
        !aris.isEmpty && markers(.bookmark, on: aris).count == Set(aris).count
    }

    /// Bookmarks every verse, or removes the bookmarks when all are already bookmarked.
    func toggleBookmarks(_ aris: [Ari]) {
        let existing = markers(.bookmark, on: aris)
        if existing.count == Set(aris).count {
            existing.forEach(context.delete)
        } else {
            let have = Set(existing.map(\.ari))
            for ari in Set(aris) where !have.contains(ari.rawValue) {
                context.insert(Marker(kind: .bookmark, ari: ari))
            }
        }
        save()
    }

    /// Sets the highlight colour on every verse; nil removes highlights.
    func setHighlight(_ color: HighlightColor?, on aris: [Ari]) {
        let existing = Dictionary(markers(.highlight, on: aris).map { ($0.ari, $0) }, uniquingKeysWith: { a, _ in a })
        for ari in Set(aris) {
            if let marker = existing[ari.rawValue] {
                if let color {
                    marker.color = color.rawValue
                    marker.modifiedAt = .now
                } else {
                    context.delete(marker)
                }
            } else if let color {
                context.insert(Marker(kind: .highlight, ari: ari, color: color.rawValue))
            }
        }
        save()
    }

    func note(on ari: Ari) -> String {
        markers(.note, on: [ari]).first?.text ?? ""
    }

    /// Saves the note; empty text deletes it.
    func setNote(_ text: String, on ari: Ari) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let existing = markers(.note, on: [ari]).first
        if trimmed.isEmpty {
            if let existing { context.delete(existing) }
        } else if let existing {
            existing.text = text
            existing.modifiedAt = .now
        } else {
            context.insert(Marker(kind: .note, ari: ari, text: text))
        }
        save()
    }

    func delete(_ marker: Marker) {
        context.delete(marker)
        save()
    }

    private func save() { try? context.save() }
}

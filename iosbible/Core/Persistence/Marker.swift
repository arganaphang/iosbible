import BibleKit
import Foundation
import SwiftData

/// A bookmark, highlight or note on one verse. Keyed by ari, so it shows in every version.
@Model
final class Marker {
    var kindRaw: Int
    /// `book << 16 | chapter << 8 | verse`
    var ari: Int
    /// Note text; unused for bookmarks and highlights.
    var text: String
    /// `HighlightColor` raw value; unused for other kinds.
    var color: Int
    var createdAt: Date
    var modifiedAt: Date

    init(kind: MarkerKind, ari: Ari, text: String = "", color: Int = 0) {
        kindRaw = kind.rawValue
        self.ari = ari.rawValue
        self.text = text
        self.color = color
        createdAt = .now
        modifiedAt = .now
    }
}

enum MarkerKind: Int, CaseIterable, Sendable {
    case bookmark = 1, note = 2, highlight = 3
}

/// Highlight colours; stored by raw value.
enum HighlightColor: Int, CaseIterable, Identifiable, Sendable {
    case yellow, green, blue, pink, orange

    var id: Int { rawValue }
}

/// A value copy of a `Marker`, safe to keep in feature state.
struct MarkerItem: Identifiable, Hashable, Sendable {
    let id: PersistentIdentifier
    let kind: MarkerKind
    let verse: Ari
    let text: String
    let color: HighlightColor
    let modifiedAt: Date

    init(_ marker: Marker) {
        id = marker.persistentModelID
        kind = MarkerKind(rawValue: marker.kindRaw) ?? .bookmark
        verse = Ari(rawValue: marker.ari)
        text = marker.text
        color = HighlightColor(rawValue: marker.color) ?? .yellow
        modifiedAt = marker.modifiedAt
    }
}

/// What is marked on each verse of one chapter, for drawing.
struct ChapterMarks: Equatable, Sendable {
    var highlights: [Int: HighlightColor] = [:]
    var bookmarks: Set<Int> = []
    var notes: Set<Int> = []
}

import BibleKit
import Foundation
import Observation
import SwiftData

/// All reads and writes of bookmarks, highlights and notes. Keeps at most one marker of each kind
/// per verse. `revision` changes after every write, so features can observe it and reload.
@Observable
final class MarkerRepository {
    private(set) var revision = 0
    /// Kept so the context's store stays alive as long as the repository.
    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private var context: ModelContext { container.mainContext }

    init(container: ModelContainer) {
        self.container = container
    }

    /// An empty repository that keeps nothing on disk, for previews and tests.
    static func inMemory() -> MarkerRepository {
        MarkerRepository(container: try! ModelContainer(
            for: Marker.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ))
    }

    // MARK: Reading

    func chapterMarks(_ chapter: Ari) -> ChapterMarks {
        let low = chapter.chapterStart.rawValue
        let high = low | 0xFF
        let descriptor = FetchDescriptor<Marker>(predicate: #Predicate { $0.ari >= low && $0.ari <= high })
        var marks = ChapterMarks()
        for marker in (try? context.fetch(descriptor)) ?? [] {
            let item = MarkerItem(marker)
            switch item.kind {
            case .highlight: marks.highlights[item.verse.verse] = item.color
            case .bookmark: marks.bookmarks.insert(item.verse.verse)
            case .note: marks.notes.insert(item.verse.verse)
            }
        }
        return marks
    }

    /// Newest first.
    func items(_ kind: MarkerKind) -> [MarkerItem] {
        let raw = kind.rawValue
        let descriptor = FetchDescriptor<Marker>(
            predicate: #Predicate { $0.kindRaw == raw },
            sortBy: [SortDescriptor(\.modifiedAt, order: .reverse)]
        )
        return ((try? context.fetch(descriptor)) ?? []).map(MarkerItem.init)
    }

    func note(on ari: Ari) -> String {
        markers(.note, on: [ari]).first?.text ?? ""
    }

    // MARK: Writing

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

    /// Saves the note; text that is empty after trimming deletes it.
    func setNote(_ text: String, on ari: Ari) {
        let existing = markers(.note, on: [ari]).first
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let existing { context.delete(existing) }
        } else if let existing {
            existing.text = text
            existing.modifiedAt = .now
        } else {
            context.insert(Marker(kind: .note, ari: ari, text: text))
        }
        save()
    }

    func delete(_ ids: [PersistentIdentifier]) {
        for id in ids {
            if let marker = context.model(for: id) as? Marker { context.delete(marker) }
        }
        save()
    }

    // MARK: Private

    private func markers(_ kind: MarkerKind, on aris: [Ari]) -> [Marker] {
        let kindRaw = kind.rawValue
        let raw = aris.map(\.rawValue)
        let descriptor = FetchDescriptor<Marker>(predicate: #Predicate { $0.kindRaw == kindRaw && raw.contains($0.ari) })
        return (try? context.fetch(descriptor)) ?? []
    }

    private func save() {
        try? context.save()
        revision += 1
    }
}

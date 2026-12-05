import BibleKit
import BibleKitCatalog
import Foundation

// MARK: - State

struct ReaderState {
    var installed: [InstalledVersion] = []
    /// Progress of the first-launch download of the default version.
    var defaultDownload: VersionLibrary.DownloadState?

    var version: InstalledVersion?
    var bible: Bible?
    /// Current book and chapter (verse is always 0).
    var position = Ari(book: 0, chapter: 1)
    var chapter: ChapterText?
    var pericopes: [PericopeBlock] = []
    var marks = ChapterMarks()

    /// Selected verse numbers in the current chapter.
    var selection: Set<Int> = []
    /// A verse to scroll to once, e.g. after following a cross-reference.
    var scrollTarget: Int?
    var destination: ReaderDestination?
    var errorMessage: String?
    var hasStarted = false

    var title: String { bible?.reference(position) ?? "" }

    var previousChapter: Ari? {
        guard let bible else { return nil }
        if position.chapter > 1 { return Ari(book: position.book, chapter: position.chapter - 1) }
        return bible.book(before: position.book).map { Ari(book: $0.id, chapter: $0.chapterCount) }
    }

    var nextChapter: Ari? {
        guard let bible, let book = bible.book(id: position.book) else { return nil }
        if position.chapter < book.chapterCount { return Ari(book: book.id, chapter: position.chapter + 1) }
        return bible.book(after: book.id).map { Ari(book: $0.id, chapter: 1) }
    }

    var selectedVerses: [Int] { selection.sorted() }
    var selectedAris: [Ari] { selectedVerses.map { position.chapterStart.withVerse($0) } }

    /// "Kejadian 1:1-3, 5"
    var selectionReference: String {
        guard let bible, !selection.isEmpty else { return "" }
        var ranges: [(Int, Int)] = []
        for v in selectedVerses {
            if let last = ranges.last, last.1 == v - 1 { ranges[ranges.count - 1].1 = v } else { ranges.append((v, v)) }
        }
        let list = ranges.map { $0.0 == $0.1 ? "\($0.0)" : "\($0.0)-\($0.1)" }.joined(separator: ", ")
        return "\(bible.reference(position)):\(list)"
    }

    /// The selected verses as plain text with their reference, for copying and sharing.
    var selectionText: String {
        guard let chapter else { return "" }
        let verses = selectedVerses.filter { $0 <= chapter.verses.count }
        let body = verses.map { v in
            let text = VerseFormatter.plainText(chapter.verses[v - 1]).trimmingCharacters(in: .whitespaces)
            return verses.count > 1 ? "\(v) \(text)" : text
        }.joined(separator: " ")
        return "\(body)\n— \(selectionReference) (\(version?.displayShortName ?? ""))"
    }

    /// The selected verses for sharing as an image or text.
    var selectionCard: ShareCardContent? {
        guard let chapter, !selection.isEmpty else { return nil }
        let verses = selectedVerses.filter { $0 <= chapter.verses.count }.map {
            ShareCardContent.Verse(
                number: $0,
                text: VerseFormatter.plainText(chapter.verses[$0 - 1]).trimmingCharacters(in: .whitespaces)
            )
        }
        return ShareCardContent(verses: verses, reference: selectionReference, versionName: version?.displayShortName ?? "")
    }
}

/// Sheets the reader can show; one at a time.
enum ReaderDestination: Identifiable, Equatable {
    case versions
    case bookPicker
    case marks
    case appearance
    /// A footnote or cross-reference from the verse text.
    case studyNote(NoteReference)
    /// The user's own note on a verse.
    case noteEditor(Ari)
    /// Share the selected verses as a story image or as text.
    case shareCard(ShareCardContent)

    var id: String {
        switch self {
        case .versions: "versions"
        case .bookPicker: "bookPicker"
        case .marks: "marks"
        case .appearance: "appearance"
        case .studyNote(let note): "studyNote-\(note.id)"
        case .noteEditor(let ari): "noteEditor-\(ari.rawValue)"
        case .shareCard(let content): "shareCard-\(content.reference)"
        }
    }
}

/// A footnote or cross-reference mark inside a verse.
struct NoteReference: Identifiable, Hashable {
    enum Kind { case footnote, xref }
    let kind: Kind
    let verse: Ari
    let field: Int

    var id: Int { verse.field(field) << 1 | (kind == .xref ? 1 : 0) }
    var arif: Int { verse.field(field) }
}

extension Ari {
    func withVerse(_ verse: Int) -> Ari { Ari(book: book, chapter: chapter, verse: verse) }
}

// MARK: - Intent

enum ReaderIntent {
    /// Restores the last version and position, and starts observing the library and markers.
    case start
    case libraryChanged(LibraryStatus)
    case markersChanged

    case openVersion(InstalledVersion)
    case downloadDefault

    case go(Ari)
    case goToPreviousChapter
    case goToNextChapter
    case scrollTargetHandled

    case toggleVerse(Int)
    case clearSelection
    case toggleBookmark
    case highlight(HighlightColor?)
    case copySelection
    case editNoteForSelection
    case shareSelection

    case present(ReaderDestination)
    case dismiss
    case dismissError
}

/// The parts of the version library the reader cares about.
struct LibraryStatus: Equatable, Sendable {
    var installed: [InstalledVersion]
    var defaultDownload: VersionLibrary.DownloadState?
}

// MARK: - Feature

struct ReaderFeature: Feature {
    struct Dependencies {
        var defaultPreset: VersionPreset
        var libraryStatus: () -> LibraryStatus
        var observeLibrary: () -> AsyncStream<LibraryStatus>
        var openBible: (InstalledVersion) throws -> Bible
        var download: (VersionPreset) -> Void
        var chapterMarks: (Ari) -> ChapterMarks
        var observeMarkers: () -> AsyncStream<Int>
        var toggleBookmarks: ([Ari]) -> Void
        var setHighlight: (HighlightColor?, [Ari]) -> Void
        var settings: SettingsRepository
        var copy: (String) -> Void
    }

    let dependencies: Dependencies

    func reduce(_ state: inout ReaderState, _ intent: ReaderIntent) -> Effect<ReaderIntent> {
        let deps = dependencies
        switch intent {
        case .start:
            guard !state.hasStarted else { return .none }
            state.hasStarted = true
            state.position = deps.settings.lastPosition ?? state.position
            apply(deps.libraryStatus(), to: &state)
            let preferred = deps.settings.lastPresetName.flatMap { name in state.installed.first { $0.presetName == name } }
            var effects: [Effect<ReaderIntent>] = [
                .run { send in for await status in deps.observeLibrary() { send(.libraryChanged(status)) } },
                .run { send in for await _ in deps.observeMarkers() { send(.markersChanged) } },
            ]
            if let version = preferred ?? preferredVersion(in: state.installed) {
                open(version, in: &state)
            } else {
                effects.append(.send(.downloadDefault))
            }
            return Effect(operations: effects.flatMap(\.operations))

        case .libraryChanged(let status):
            apply(status, to: &state)
            if let current = state.version {
                if let fresh = status.installed.first(where: { $0.presetName == current.presetName }) {
                    // Re-open after an update replaced the file.
                    if fresh != current { open(fresh, in: &state) }
                } else {
                    // The open version was deleted.
                    close(&state)
                    if let next = preferredVersion(in: status.installed) { open(next, in: &state) }
                }
            } else if let first = preferredVersion(in: status.installed) {
                open(first, in: &state)
            }
            return savePosition(state)

        case .markersChanged:
            state.marks = deps.chapterMarks(state.position)
            return .none

        case .openVersion(let version):
            open(version, in: &state)
            if state.destination == .versions { state.destination = nil }
            return savePosition(state)

        case .downloadDefault:
            let preset = deps.defaultPreset
            guard !state.installed.contains(where: { $0.presetName == preset.presetName }) else { return .none }
            return .run { _ in deps.download(preset) }

        case .go(let ari):
            load(ari, in: &state)
            if case .studyNote = state.destination { state.destination = nil }
            if state.destination == .bookPicker || state.destination == .marks { state.destination = nil }
            return savePosition(state)

        case .goToPreviousChapter:
            guard let target = state.previousChapter else { return .none }
            load(target, in: &state)
            return savePosition(state)

        case .goToNextChapter:
            guard let target = state.nextChapter else { return .none }
            load(target, in: &state)
            return savePosition(state)

        case .scrollTargetHandled:
            state.scrollTarget = nil
            return .none

        case .toggleVerse(let verse):
            if state.selection.contains(verse) { state.selection.remove(verse) } else { state.selection.insert(verse) }
            return .none

        case .clearSelection:
            state.selection.removeAll()
            return .none

        case .toggleBookmark:
            let aris = state.selectedAris
            return .run { _ in deps.toggleBookmarks(aris) }

        case .highlight(let color):
            let aris = state.selectedAris
            let allSame = color != nil && state.selectedVerses.allSatisfy { state.marks.highlights[$0] == color }
            // Picking the colour every selected verse already has removes it.
            let newColor = allSame ? nil : color
            return .run { _ in deps.setHighlight(newColor, aris) }

        case .copySelection:
            let text = state.selectionText
            state.selection.removeAll()
            return .run { _ in deps.copy(text) }

        case .editNoteForSelection:
            guard state.selection.count == 1, let ari = state.selectedAris.first else { return .none }
            state.destination = .noteEditor(ari)
            return .none

        case .shareSelection:
            guard let card = state.selectionCard else { return .none }
            state.destination = .shareCard(card)
            return .none

        case .present(let destination):
            state.destination = destination
            return .none

        case .dismiss:
            if case .noteEditor = state.destination { state.selection.removeAll() }
            state.destination = nil
            return .none

        case .dismissError:
            state.errorMessage = nil
            return .none
        }
    }

    // MARK: Helpers

    private func apply(_ status: LibraryStatus, to state: inout ReaderState) {
        state.installed = status.installed
        state.defaultDownload = status.defaultDownload
    }

    /// The default version if installed, otherwise the first one.
    private func preferredVersion(in installed: [InstalledVersion]) -> InstalledVersion? {
        installed.first { $0.presetName == dependencies.defaultPreset.presetName } ?? installed.first
    }

    private func open(_ version: InstalledVersion, in state: inout ReaderState) {
        do {
            state.bible = try dependencies.openBible(version)
            state.version = version
            load(state.position, in: &state)
        } catch {
            state.errorMessage = String(localized: "Could not open \(version.longName): \(error.localizedDescription)")
        }
    }

    private func close(_ state: inout ReaderState) {
        state.version = nil
        state.bible = nil
        state.chapter = nil
        state.pericopes = []
        state.selection = []
    }

    /// Loads a chapter. Versions without that book fall back to their first book.
    private func load(_ ari: Ari, in state: inout ReaderState) {
        guard let bible = state.bible,
              let book = bible.book(id: ari.book).flatMap({ $0.chapterCount > 0 ? $0 : nil })
                ?? bible.books.first(where: { $0.chapterCount > 0 })
        else { return }
        let chapterNumber = book.id == ari.book ? min(max(ari.chapter, 1), book.chapterCount) : 1
        do {
            state.chapter = try bible.chapter(book: book.id, chapter: chapterNumber)
        } catch {
            state.errorMessage = error.localizedDescription
            return
        }
        // Some versions repeat the book name as a heading before 1:1; the toolbar already shows it.
        let bookName = book.shortName.trimmingCharacters(in: .whitespaces)
        state.pericopes = bible.pericopes(book: book.id, chapter: chapterNumber).filter {
            $0.title.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(bookName) != .orderedSame
        }
        let newPosition = Ari(book: book.id, chapter: chapterNumber)
        if newPosition != state.position { state.selection = [] }
        state.position = newPosition
        state.scrollTarget = ari.verse > 0 && ari.chapterStart == newPosition ? ari.verse : nil
        state.marks = dependencies.chapterMarks(newPosition)
    }

    private func savePosition(_ state: ReaderState) -> Effect<ReaderIntent> {
        guard state.bible != nil else { return .none }
        let settings = dependencies.settings
        let position = state.position
        let preset = state.version?.presetName
        return .run { _ in settings.savePosition(position, presetName: preset) }
    }
}

import BibleKit
import BibleKitCatalog
import Foundation
import Observation

/// App state: which version is open, where the reader is, and the loaded chapter.
@Observable
final class ReaderModel {
    let library: VersionLibrary

    private(set) var version: InstalledVersion?
    private(set) var bible: Bible?
    /// Current book and chapter (verse is always 0).
    private(set) var position = Ari(book: 0, chapter: 1)
    private(set) var chapter: ChapterText?
    private(set) var pericopes: [PericopeBlock] = []
    /// A verse the reader should scroll to once, e.g. after following a cross-reference.
    var scrollTarget: Int?
    var errorMessage: String?

    private let defaults = UserDefaults.standard
    private enum Key {
        static let preset = "reader.preset"
        static let ari = "reader.ari"
    }

    /// Terjemahan Baru: listed in the version picker and downloaded on first launch.
    /// The server serves it but leaves it out of its list, so the app adds it.
    static let defaultPreset = VersionPreset(
        locale: "in",
        presetName: "in-tb",
        shortName: "TB",
        longName: "Terjemahan Baru",
        description: "Terjemahan Baru (1974), Lembaga Alkitab Indonesia",
        modifyTime: 0,
        groupOrder: 5
    )

    init(library: VersionLibrary? = nil) {
        let library = library ?? VersionLibrary()
        library.additionalPresets = [Self.defaultPreset]
        self.library = library
        let saved = defaults.integer(forKey: Key.ari)
        if saved != 0 { position = Ari(rawValue: saved).chapterStart }
        let preferred = defaults.string(forKey: Key.preset).flatMap(library.installedVersion(named:))
        if let version = preferred ?? library.installedVersion(named: Self.defaultPreset.presetName) ?? library.installed.first {
            open(version)
        } else {
            downloadDefault()
        }
    }

    /// Downloads the default version (first launch, or retry from the welcome screen).
    func downloadDefault() {
        let name = Self.defaultPreset.presetName
        guard library.installedVersion(named: name) == nil else { return }
        library.clearFailure(name)
        library.download(Self.defaultPreset)
    }

    var defaultDownloadState: VersionLibrary.DownloadState? {
        library.downloads[Self.defaultPreset.presetName]
    }

    // MARK: Versions

    func open(_ version: InstalledVersion) {
        do {
            let bible = try library.open(version)
            self.version = version
            self.bible = bible
            defaults.set(version.presetName, forKey: Key.preset)
            go(to: position)
        } catch {
            errorMessage = "Could not open \(version.longName): \(error.localizedDescription)"
        }
    }

    /// Opens a version when none is open yet, e.g. right after the first download.
    func openFirstIfNeeded() {
        guard version == nil else { return }
        if let first = library.installedVersion(named: Self.defaultPreset.presetName) ?? library.installed.first {
            open(first)
        }
    }

    func remove(_ version: InstalledVersion) {
        let wasOpen = version.presetName == self.version?.presetName
        library.remove(version)
        guard wasOpen else { return }
        self.version = nil
        bible = nil
        chapter = nil
        pericopes = []
        if let next = library.installed.first { open(next) }
    }

    /// Re-opens the current version after its file was replaced by an update.
    func reloadIfUpdated() {
        guard let current = version, let fresh = library.installedVersion(named: current.presetName),
              fresh != current else { return }
        open(fresh)
    }

    // MARK: Navigation

    var title: String {
        guard let bible else { return "" }
        return bible.reference(position)
    }

    func go(to ari: Ari) {
        // Not every version has every book; fall back to the first one it does have.
        guard let bible,
              let book = bible.book(id: ari.book).flatMap({ $0.chapterCount > 0 ? $0 : nil })
                ?? bible.books.first(where: { $0.chapterCount > 0 })
        else { return }
        let chapterNumber = book.id == ari.book ? min(max(ari.chapter, 1), book.chapterCount) : 1
        do {
            chapter = try bible.chapter(book: book.id, chapter: chapterNumber)
            // Some versions repeat the book name as a heading before 1:1; the toolbar already shows it.
            let bookName = book.shortName.trimmingCharacters(in: .whitespaces)
            pericopes = bible.pericopes(book: book.id, chapter: chapterNumber).filter {
                $0.title.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(bookName) != .orderedSame
            }
            position = Ari(book: book.id, chapter: chapterNumber)
            scrollTarget = ari.verse > 0 && ari.chapterStart == position ? ari.verse : nil
            defaults.set(position.rawValue, forKey: Key.ari)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    var previousChapter: Ari? {
        guard let bible else { return nil }
        if position.chapter > 1 { return Ari(book: position.book, chapter: position.chapter - 1) }
        guard let book = bible.book(before: position.book) else { return nil }
        return Ari(book: book.id, chapter: book.chapterCount)
    }

    var nextChapter: Ari? {
        guard let bible, let book = bible.book(id: position.book) else { return nil }
        if position.chapter < book.chapterCount { return Ari(book: book.id, chapter: position.chapter + 1) }
        return bible.book(after: book.id).map { Ari(book: $0.id, chapter: 1) }
    }
}

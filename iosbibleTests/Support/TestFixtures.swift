import BibleKit
import BibleKitCatalog
import Foundation
@testable import iosbible

enum TestFixtures {
    /// Genesis (2 chapters), Exodus (1) and John (3), with a book-name heading and a real heading.
    static let bible: Bible = {
        var b = Yes2Builder()
        b.shortName = "TST"
        b.books = [
            .init(id: 0, name: "Kejadian", chapters: [["Gen 1:1", "Gen 1:2", "Gen 1:3"], ["Gen 2:1", "Gen 2:2"]]),
            .init(id: 1, name: "Keluaran", chapters: [["Exo 1:1"]]),
            .init(id: 42, name: "Yohanes", chapters: [["Jn 1:1"], ["Jn 2:1"], ["Jn 3:1", "Jn 3:2"]]),
        ]
        b.pericopes = [
            (Ari(book: 0, chapter: 1, verse: 1).rawValue, "Kejadian", []),
            (Ari(book: 0, chapter: 1, verse: 1).rawValue, "Penciptaan", []),
        ]
        return try! Bible(data: b.build())
    }()

    static func version(_ name: String, modifyTime: Int = 1) -> InstalledVersion {
        let json = """
        {"presetName":"\(name)","shortName":"\(name.uppercased())","longName":"Version \(name)","locale":"in",
         "modifyTime":\(modifyTime),"filename":"\(name).yes","installedAt":0}
        """
        return try! JSONDecoder().decode(InstalledVersion.self, from: Data(json.utf8))
    }

    static let defaultPreset = VersionPreset(
        locale: "in", presetName: "in-tb", shortName: "TB", longName: "Terjemahan Baru",
        description: nil, modifyTime: 0, groupOrder: 5
    )

    static func preset(_ name: String, locale: String = "en", group: Int = 0, hidden: Bool? = nil) -> VersionPreset {
        VersionPreset(locale: locale, presetName: name, shortName: name.uppercased(), longName: "Version \(name)",
                      description: nil, modifyTime: 10, groupOrder: group, hidden: hidden)
    }
}

/// Records what the reader asked its dependencies to do.
@MainActor
final class ReaderSpy {
    var downloads: [String] = []
    var copied: [String] = []
    var opened: [String] = []
    var bookmarked: [[Ari]] = []
    var highlighted: [(HighlightColor?, [Ari])] = []
    var marks = ChapterMarks()
    var status = LibraryStatus(installed: [], defaultDownload: nil)
    var openError: Error?
    let defaults = UserDefaults(suiteName: "ReaderSpy-\(UUID().uuidString)")!

    func feature() -> ReaderFeature {
        ReaderFeature(dependencies: .init(
            defaultPreset: TestFixtures.defaultPreset,
            libraryStatus: { self.status },
            observeLibrary: { AsyncStream { $0.finish() } },
            openBible: { version in
                self.opened.append(version.presetName)
                if let error = self.openError { throw error }
                return TestFixtures.bible
            },
            download: { self.downloads.append($0.presetName) },
            chapterMarks: { _ in self.marks },
            observeMarkers: { AsyncStream { $0.finish() } },
            toggleBookmarks: { self.bookmarked.append($0) },
            setHighlight: { self.highlighted.append(($0, $1)) },
            settings: SettingsRepository(defaults: defaults),
            copy: { self.copied.append($0) }
        ))
    }
}

extension Effect {
    /// Runs the effect's operations and collects the intents they send.
    @MainActor
    func run() async -> [Intent] {
        var sent: [Intent] = []
        for operation in operations {
            await operation { sent.append($0) }
        }
        return sent
    }
}

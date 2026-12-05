import Foundation
import Testing
@testable import BibleKitCatalog

struct CatalogTests {
    @Test func bundledCatalogDecodes() throws {
        let catalog = VersionCatalog.bundled
        #expect(catalog.presets.count > 100)
        let kjv = try #require(catalog.preset(named: "en-kjv"))
        #expect(kjv.locale == "en")
        #expect(kjv.modifyTime > 0)
        #expect(catalog.groupTitle(for: 10) == "English")
    }

    @Test func downloadURL() {
        let url = CatalogClient().downloadURL(for: "en-kjv")
        #expect(url.absoluteString == "https://api.alkitab.app/versions/get_yes?preset_name=en-kjv")
    }

    @Test @MainActor func libraryStartsEmpty() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let library = VersionLibrary(directory: dir)
        #expect(library.installed.isEmpty)
        #expect(!library.catalog.presets.isEmpty)
    }

    @Test func addingPresets() {
        let extra = VersionPreset(locale: "in", presetName: "in-tb", shortName: "TB", longName: "Terjemahan Baru",
                                  description: nil, modifyTime: 0, groupOrder: 5)
        let catalog = VersionCatalog.bundled.adding([extra])
        #expect(catalog.preset(named: "in-tb") == extra)
        #expect(catalog.presets.count == VersionCatalog.bundled.presets.count + 1)
        #expect(catalog.adding([extra]).presets.count == catalog.presets.count)
    }
}

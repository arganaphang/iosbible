import BibleKitCatalog
import Testing
@testable import iosbible

@MainActor
struct VersionsFeatureTests {
    let catalog = VersionCatalog(
        presets: [
            TestFixtures.preset("in-tb", locale: "in", group: 5),
            TestFixtures.preset("en-kjv", locale: "en", group: 10),
            TestFixtures.preset("en-web", locale: "en", group: 10),
            TestFixtures.preset("sw-a", locale: "sw"),
            TestFixtures.preset("fr-a", locale: "fr"),
            TestFixtures.preset("en-hidden", locale: "en", group: 10, hidden: true),
        ],
        groupOrderDisplay: ["5": "Recommended", "10": "English"]
    )

    @Test func sectionsGroupByServerGroupThenLanguage() {
        let sections = VersionSections.make(catalog: catalog, installed: [], query: "")
        #expect(sections.map(\.title) == ["Recommended", "English", "French", "Swahili"])
        #expect(sections[1].presets.map(\.presetName) == ["en-kjv", "en-web"])
    }

    @Test func installedAndHiddenAreLeftOut() {
        let sections = VersionSections.make(catalog: catalog, installed: [TestFixtures.version("en-kjv")], query: "")
        let names = sections.flatMap(\.presets).map(\.presetName)
        #expect(!names.contains("en-kjv"))
        #expect(!names.contains("en-hidden"))
    }

    @Test func searchMatchesNamesAndLanguage() {
        #expect(VersionSections.make(catalog: catalog, installed: [], query: "WEB").flatMap(\.presets).map(\.presetName) == ["en-web"])
        #expect(VersionSections.make(catalog: catalog, installed: [], query: "swahili").flatMap(\.presets).map(\.presetName) == ["sw-a"])
    }

    @Test func updateBadge() {
        var state = VersionsState()
        state.library.catalog = catalog
        #expect(state.hasUpdate(TestFixtures.version("en-kjv", modifyTime: 5)))
        #expect(!state.hasUpdate(TestFixtures.version("en-kjv", modifyTime: 10)))
        #expect(!state.hasUpdate(TestFixtures.version("en-kjv", modifyTime: 0)))
    }

    @Test func downloadByCodeUsesCatalogPresetOrMakesOne() async {
        var downloaded: [VersionPreset] = []
        let feature = VersionsFeature(dependencies: .init(
            snapshot: { LibrarySnapshot() }, observe: { AsyncStream { $0.finish() } },
            refreshCatalog: {}, download: { downloaded.append($0) }, cancel: { _ in },
            clearFailure: { _ in }, remove: { _ in }
        ))
        var state = VersionsState()
        state.library.catalog = catalog
        _ = feature.reduce(&state, .codeChanged("  EN-KJV "))
        for intent in await feature.reduce(&state, .downloadCode).run() {
            _ = await feature.reduce(&state, intent).run()
        }
        _ = feature.reduce(&state, .codeChanged("xx-new"))
        for intent in await feature.reduce(&state, .downloadCode).run() {
            _ = await feature.reduce(&state, intent).run()
        }
        #expect(downloaded.map(\.presetName) == ["en-kjv", "xx-new"])
        #expect(downloaded[0].longName == "Version en-kjv")
    }
}

import BibleKit
import BibleKitCatalog
import Foundation
import Testing
@testable import iosbible

@MainActor
struct ReaderFeatureTests {
    let spy = ReaderSpy()

    private func started(installed: [InstalledVersion] = [TestFixtures.version("in-tb")]) -> (ReaderFeature, ReaderState) {
        spy.status.installed = installed
        let feature = spy.feature()
        var state = ReaderState()
        _ = feature.reduce(&state, .start)
        return (feature, state)
    }

    @Test func startOpensDefaultVersionAtGenesis1() {
        let (_, state) = started(installed: [TestFixtures.version("en-kjv"), TestFixtures.version("in-tb")])
        #expect(state.version?.presetName == "in-tb")
        #expect(state.position == Ari(book: 0, chapter: 1))
        #expect(state.chapter?.verses.count == 3)
        #expect(state.title == "Kejadian 1")
    }

    @Test func startRestoresLastVersionAndPosition() {
        SettingsRepository(defaults: spy.defaults).savePosition(Ari(book: 42, chapter: 3), presetName: "en-kjv")
        let (_, state) = started(installed: [TestFixtures.version("in-tb"), TestFixtures.version("en-kjv")])
        #expect(state.version?.presetName == "en-kjv")
        #expect(state.title == "Yohanes 3")
    }

    @Test func startWithNothingInstalledDownloadsDefault() async {
        spy.status.installed = []
        let feature = spy.feature()
        var state = ReaderState()
        let effect = feature.reduce(&state, .start)
        #expect(state.bible == nil)
        // The effect list includes the library/marker observers (which finish at once) and `.downloadDefault`.
        let sent = await effect.run()
        #expect(sent.contains { if case .downloadDefault = $0 { true } else { false } })
        _ = await feature.reduce(&state, .downloadDefault).run()
        #expect(spy.downloads == ["in-tb"])
    }

    @Test func bookNameHeadingIsDropped() {
        let (_, state) = started()
        #expect(state.pericopes.map(\.title) == ["Penciptaan"])
    }

    @Test func chapterNavigationCrossesBooks() {
        var (feature, state) = started()
        _ = feature.reduce(&state, .goToNextChapter)
        #expect(state.position == Ari(book: 0, chapter: 2))
        _ = feature.reduce(&state, .goToNextChapter)
        #expect(state.position == Ari(book: 1, chapter: 1))
        _ = feature.reduce(&state, .goToPreviousChapter)
        #expect(state.position == Ari(book: 0, chapter: 2))
        _ = feature.reduce(&state, .go(Ari(book: 0, chapter: 1)))
        #expect(state.previousChapter == nil)
    }

    @Test func goToMissingBookFallsBackAndClampsChapter() {
        var (feature, state) = started()
        _ = feature.reduce(&state, .go(Ari(book: 42, chapter: 99)))
        #expect(state.position == Ari(book: 42, chapter: 3))
        _ = feature.reduce(&state, .go(Ari(book: 30, chapter: 1)))
        #expect(state.position == Ari(book: 0, chapter: 1))
    }

    @Test func goToVerseSetsScrollTargetAndClosesSheet() {
        var (feature, state) = started()
        state.destination = .marks
        _ = feature.reduce(&state, .go(Ari(book: 42, chapter: 3, verse: 2)))
        #expect(state.scrollTarget == 2)
        #expect(state.destination == nil)
        _ = feature.reduce(&state, .scrollTargetHandled)
        #expect(state.scrollTarget == nil)
    }

    @Test func selectionReferenceAndTextAndClearOnChapterChange() {
        var (feature, state) = started()
        for v in [3, 1, 2] { _ = feature.reduce(&state, .toggleVerse(v)) }
        #expect(state.selectionReference == "Kejadian 1:1-3")
        _ = feature.reduce(&state, .toggleVerse(2))
        #expect(state.selectionReference == "Kejadian 1:1, 3")
        #expect(state.selectionText == "1 Gen 1:1 3 Gen 1:3\n— Kejadian 1:1, 3 (IN-TB)")
        _ = feature.reduce(&state, .goToNextChapter)
        #expect(state.selection.isEmpty)
    }

    @Test func copyClearsSelectionAndCopiesText() async {
        var (feature, state) = started()
        _ = feature.reduce(&state, .toggleVerse(2))
        _ = await feature.reduce(&state, .copySelection).run()
        #expect(state.selection.isEmpty)
        #expect(spy.copied == ["Gen 1:2\n— Kejadian 1:2 (IN-TB)"])
    }

    @Test func highlightSameColourAgainRemovesIt() async {
        var (feature, state) = started()
        _ = feature.reduce(&state, .toggleVerse(1))
        _ = await feature.reduce(&state, .highlight(.green)).run()
        state.marks.highlights[1] = .green
        _ = await feature.reduce(&state, .highlight(.green)).run()
        #expect(spy.highlighted.map(\.0) == [.green, nil])
        #expect(spy.highlighted.allSatisfy { $0.1 == [Ari(book: 0, chapter: 1, verse: 1)] })
    }

    @Test func noteEditorOnlyForSingleVerse() {
        var (feature, state) = started()
        _ = feature.reduce(&state, .toggleVerse(1))
        _ = feature.reduce(&state, .toggleVerse(2))
        _ = feature.reduce(&state, .editNoteForSelection)
        #expect(state.destination == nil)
        _ = feature.reduce(&state, .toggleVerse(2))
        _ = feature.reduce(&state, .editNoteForSelection)
        #expect(state.destination == .noteEditor(Ari(book: 0, chapter: 1, verse: 1)))
        _ = feature.reduce(&state, .dismiss)
        #expect(state.destination == nil)
        #expect(state.selection.isEmpty)
    }

    @Test func deletingOpenVersionOpensAnother() {
        var (feature, state) = started(installed: [TestFixtures.version("in-tb"), TestFixtures.version("en-kjv")])
        _ = feature.reduce(&state, .libraryChanged(LibraryStatus(installed: [TestFixtures.version("en-kjv")])))
        #expect(state.version?.presetName == "en-kjv")
        _ = feature.reduce(&state, .libraryChanged(LibraryStatus(installed: [])))
        #expect(state.version == nil)
        #expect(state.chapter == nil)
    }

    @Test func firstDownloadOpensIt() {
        var (feature, state) = started(installed: [])
        #expect(state.bible == nil)
        _ = feature.reduce(&state, .libraryChanged(LibraryStatus(installed: [TestFixtures.version("in-tb")])))
        #expect(state.version?.presetName == "in-tb")
        #expect(state.chapter != nil)
    }

    @Test func updatedVersionIsReopened() {
        var (feature, state) = started()
        _ = feature.reduce(&state, .libraryChanged(LibraryStatus(installed: [TestFixtures.version("in-tb", modifyTime: 2)])))
        #expect(spy.opened == ["in-tb", "in-tb"])
        #expect(state.version?.modifyTime == 2)
    }

    @Test func openFailureShowsError() {
        spy.openError = BibleError.notABibleFile
        let (_, state) = started()
        #expect(state.bible == nil)
        #expect(state.errorMessage?.contains("Version in-tb") == true)
    }

    @Test func positionIsSaved() async {
        var (feature, state) = started()
        _ = await feature.reduce(&state, .go(Ari(book: 42, chapter: 2))).run()
        let settings = SettingsRepository(defaults: spy.defaults)
        #expect(settings.lastPosition == Ari(book: 42, chapter: 2))
        #expect(settings.lastPresetName == "in-tb")
    }
}
